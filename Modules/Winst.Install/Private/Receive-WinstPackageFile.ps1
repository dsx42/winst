#Requires -Version 5.1

function Receive-WinstPackageFile {
    <#
    .SYNOPSIS
        下载并校验文件，网络错误按原策略重试，摘要不符时另建任务从头下载一次。
    #>
    param([hashtable]$Context, $Plan, $FilePlan, [string]$PkgDir, [string]$Id, [string]$SourceName,
        [int]$FileSeq, [hashtable]$Retry, [switch]$Bootstrap, [switch]$Quiet, [switch]$StageOnly, [switch]$RefreshOnly)

    $name = [string]$FilePlan['Name']
    $url = [string]$FilePlan['Url']
    $paste = Get-EntryBool $FilePlan['Decl'] 'thenPasteUrl'
    $downloadDir = Join-WinstPath $PkgDir 'winst-download'
    $session = $null
    $published = $null
    try {
        $headers = $null
        if (-not $paste) {
            $headers = Get-WinstPageDownloadHeaders -Context $Context -Plan $Plan -SourceName $SourceName -Id $Id -Index $FileSeq -Url $url
        }
        $refresh = $RefreshOnly -or (-not $paste -and ($null -eq $headers -or [bool]$Retry['Refresh']))
        $Retry.Remove('Refresh')
        $version = Get-EntryString -Entry $FilePlan['Decl'] -Key 'version'
        $expected = $FilePlan['ResolvedChecksum']
        if (-not $expected -and -not $refresh) {
            $expected = Get-WinstExpectedHash -Context $Context -FileName $name -FileDecl $FilePlan['Decl'] -IgnoreCachedHash
            if (-not $expected.Ok) { return $expected }
        }
        $expectedSize = $null
        $batch = Get-WinstState -Name WinstDownloadBatch
        if ($batch -and $batch.Started) {
            # 同批多个目标可引用同一依赖。校验已重试失败时，不为后续目标再建一轮任务。
            $hash = if ($expected) { $expected.Hash } else { (Get-EntryString $FilePlan.Decl 'hash').Trim() }
            $key = Get-WinstBatchFileKey -Context $Context -Plan $Plan -FilePlan $FilePlan -SourceName $SourceName -Hash $hash
            if ($batch.ChecksumFailures.Contains($key)) {
                return @{ Ok = $false; Network = $false; Error = ('{0} 在本批重新下载后校验仍未通过，已跳过重复下载。' -f $name) }
            }
            if ($paste) { $session = $batch.Sessions[$key] }
        }
        if ($paste) {
            if ($session -and $session.Failure) { return $session.Failure }
            if (-not $session -or -not $session.Url -or (-not $StageOnly -and -not $session.Deferred)) {
                if ($batch) { $batch.RetryIds[$Id] = $true }
                return @{ Ok = $false; Network = $false
                    Error = ('{0} 的取包计划或任务已变化，本批没有匹配的可用直链，请重试下载。' -f $Id) }
            }
            $session.Retry['Restart'] = [bool]$Retry['Restart']
            $Retry = $session.Retry
            $headers = @{ 'User-Agent' = $session.UserAgent }
            $expectedSize = $session.Size
            $FilePlan['Size'] = $expectedSize
            $Quiet = $false
        }
        # 确认需要传输后再说明原因。刷新来源会重建计划，相同的提示只显示一次。
        if (-not $Quiet -and -not $StageOnly -and $FilePlan['Reason']) {
            $notice = '{0}: {1}' -f $name, $FilePlan['Reason']
            if ($Retry['ShownReason'] -cne $notice) {
                Write-Host ('    ' + $notice) -ForegroundColor DarkYellow
                $Retry['ShownReason'] = $notice
            }
        }
        if (-not $RefreshOnly) {
            Assert-WinstSafeWritePath -Path $downloadDir -Directory
            $null = New-Item -ItemType Directory -Path $downloadDir -Force -ErrorAction Stop
        }
        $proxies = @(Get-WinstProxyAttempts -Context $Context -Download)
        while ($true) {
            $timer = New-Object Diagnostics.Stopwatch
            $sizeText = Format-WinstDownloadSizeText -Size $FilePlan['Size']
            $dl = $null
            if ($refresh) {
                $timer.Start()
                try {
                    $live = Get-WinstLiveResolvedFileUrl -Context $Context -Id $Id -PreferSource $SourceName -Index $FileSeq -FileName $name
                    if (-not $live.Ok) { throw $live.Error }
                    if ($null -eq $live.Headers) { throw '刷新来源后仍未取得浏览器会话' }
                    # 实时取址可能带回不同的清单，未纳入已确认计划的新依赖不能被跳过。
                    $dependencies = @(Get-EntryArray $Plan 'dependencies')
                    foreach ($dependency in @(Get-EntryArray $live.Plan 'dependencies')) {
                        if ($dependency -cnotin $dependencies) {
                            return @{ Ok = $false; Network = $false
                                Error = ('刷新来源后「{0}」新增依赖「{1}」，请重新执行以确认依赖和所需直链。' -f $Id, $dependency) }
                        }
                    }
                    $freshHash = Get-WinstExpectedHash -Context $Context -FileName $live.Name -FileDecl $live.File -IgnoreCachedHash
                    if (-not $freshHash.Ok) {
                        if (-not $freshHash.Network) { return $freshHash }
                        throw $freshHash.Error
                    }
                } catch {
                    $dl = @{ Ok = $false; FailureKind = 'Resolve'; Error = ('刷新下载链接失败：{0}' -f $_.Exception.Message) }
                }
                if (-not $dl) {
                    # 链接改变时用非空来源摘要确认文件身份，声明的版本也须匹配。
                    $sameFile = -not $RefreshOnly -and $expected -and -not (Get-EntryBool $live.File 'thenPasteUrl') -and $name -ieq $live.Name -and $version -ceq $live.Version -and
                        $Plan.version -ceq $live.Plan.version -and $expected.Hash -ieq $freshHash.Hash -and
                        ($url -ceq $live.Url -or $expected.Hash)
                    if (-not $sameFile) {
                        $Retry['Restart'] = [bool]$Retry['Restart'] -or ($expected -and $Retry['Attempts'] -gt 0)
                        # 摘要随新文件计划传递，请求头按新地址从本次浏览器会话取得。
                        return @{ Ok = $false; RefreshPlan = $live.Plan; ResolvedChecksum = $freshHash }
                    }
                    $expected = $freshHash
                    $headers = $live.Headers
                    $url = $live.Url
                    $FilePlan['Decl'] = $live.File
                    if ($null -ne $live.Size) {
                        $FilePlan['Size'] = $live.Size
                        $sizeText = Format-WinstDownloadSizeText -Size $live.Size
                    }
                }
            }
            $proxy = $proxies[[Math]::Min([int]$Retry['Attempts'], $proxies.Count - 1)]
            # 同一会话首轮复用预检。切换代理时须重新确认直链在新连接上仍有效。
            if ($paste -and $proxy -cne $session.Proxy) {
                $timer.Start()
                $probe = Test-WinstPastedUrl -Url $session.Url -PageUrl $session.File.pageUrl -LandingUrl $url `
                    -FileName $session.File.sourceFileName -ProxyUrl $proxy -UserAgent $session.UserAgent
                if ($probe.Ok) {
                    $session.Proxy = $proxy
                    $session.Size = $probe.Size
                    $FilePlan['Size'] = $probe.Size
                    $expectedSize = $probe.Size
                    $sizeText = Format-WinstDownloadSizeText -Size $expectedSize
                } else { $dl = $probe }
            }
            if (-not $dl) {
                $request = @{
                    Context = $Context; Url = $url; DestDir = $downloadDir; FileName = $name
                    Headers = $headers; ProxyUrl = $proxy; Version = $version; ExpectedHash = $expected.Hash
                    SourceName = $SourceName; PackageVersion = [string]$Plan.version
                    Restart = [bool]$Retry['Restart']; Bootstrap = $Bootstrap
                    SizeText = $sizeText; Quiet = $Quiet
                }
                if ($paste) {
                    $request['PastedFile'] = $FilePlan.Decl
                    $request['Url'] = $session.Url
                }
                $request['OnProgress'] = New-WinstDownloadProgress -Quiet:$Quiet
                try {
                    $timer.Restart()
                    $dl = Invoke-WinstPackageDownload @request
                    if ($dl['FailureKind'] -eq 'MissingEngine') {
                        $engine = Confirm-WinstDownloadEngine -Context $Context -Quiet:$Quiet
                        if (-not $engine.Ok) { return @{ Ok = $false; Error = ('下载引擎不可用：{0}' -f $engine.Error); Network = $true } }
                        $timer.Restart()
                        $dl = Invoke-WinstPackageDownload @request
                    }
                } finally {
                    if ($request.OnProgress) { $null = & $request.OnProgress $null $null 'End' }
                }
                $Retry.Remove('Restart')
            }
            $timer.Stop()
            $stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
            $attempt = '下载'
            if ($Retry['ChecksumRetried']) { $attempt = '重新下载' }
            elseif ($Retry['Attempts'] -gt 0) { $attempt = '第 {0} 次重试' -f $Retry['Attempts'] }
            $summary = '[{0}] {1}（{2}）{3}耗时 {4:F1} 秒' -f $stamp, $name, $sizeText, $attempt, $timer.Elapsed.TotalSeconds
            if ($dl.Ok) {
                if (-not $Quiet) {
                    $next = if ($expected.Hash) { '正在校验 {0}……' -f $expected.Algorithm } else { '传输完成。' }
                    Write-Host ('    {0}，{1}' -f $summary, $next) -ForegroundColor Gray
                }
                $published = Publish-WinstPackageFile -Context $Context -FilePlan $FilePlan -Plan $Plan -SourceName $SourceName -Download $dl -Expected $expected `
                    -DestDir $downloadDir -StageOnly:$StageOnly -ExpectedSize $expectedSize
                if ($published.Ok -and $expected.Hash -and -not $Quiet) {
                    Write-Host ('    {0} 的 {1} 校验通过。' -f $name, $expected.Algorithm) -ForegroundColor Green
                }
                $mismatch = $published['Mismatch']
                if (-not $mismatch) { return $published }

                $details = "      期望：{0}`n      实际：{1}" -f $mismatch.ExpectedHash.ToLowerInvariant(), $mismatch.ActualHash.ToLowerInvariant()
                if ($Retry['ChecksumRetried']) {
                    if ($batch -and $batch.Started) { $batch.ChecksumFailures[$key] = $true }
                    $published.Error = ("{0} 重新下载后 {1} 校验仍未通过。`n{2}`n" +
                        "    下载内容可能异常，或软件源的校验值已失效。请稍后重试或切换网络。`n    失败文件保留在 {3}") -f $name, $mismatch.Algorithm, $details, $published.Path
                    return $published
                }

                # 复用当前地址、请求头和预期摘要，不消耗网络重试次数，也不切换代理。
                $Retry['ChecksumRetried'] = $true
                $Retry['Restart'] = $true
                $refresh = $false
                if (-not $Quiet) {
                    Write-Host ("    {0} 的 {1} 校验失败。`n{2}" -f $name, $mismatch.Algorithm, $details) -ForegroundColor Yellow
                    Write-Host '    2 秒后新建任务，从头下载（校验重试 1/1）……' -ForegroundColor Yellow
                }
                Start-Sleep -Seconds 2
                continue
            }

            $kind = $dl['FailureKind']
            $errorText = $dl.Error
            $http = $kind -eq 'Http'
            $missing = -not $paste -and $http -and $dl['StatusCode'] -eq 404
            $expired = $paste -and $http -and $dl['StatusCode'] -in @(400,401,403,404,410)
            if ($expired) {
                $session.Url = ''
                $errorText = '临时直链被拒绝或已失效（HTTP {0}），请检查链接和代理，重新获取直链' -f $dl['StatusCode']
            } elseif ($http -and $dl['StatusCode'] -in @(404, 410)) { $errorText = '这个地址找不到文件（HTTP {0}）：{1}。{2}' -f $dl['StatusCode'], $url, $dl.Error }
            elseif ($http -and $dl['StatusCode']) { $errorText = '文件服务器返回 HTTP {0}。{1}' -f $dl['StatusCode'], $dl.Error }
            $refresh = -not $paste -and ($http -or $kind -in @('RefreshSource','Resolve') -or
                ($kind -eq 'Interrupted' -and $Plan.download.kind -eq 'page' -and ([uri]$url).Query.Length -gt 1))
            $next = '重试下载'
            if ($refresh) { $next = '刷新下载链接并重试' }
            $reason = '{0}，{1}' -f $summary, $errorText
            if ($expired -or $missing -or -not (Wait-WinstDownloadRetry -Retry $Retry -Kind $kind -Reason $reason -Next $next -Quiet:$Quiet)) {
                return @{ Ok = $false; DownloadFailed = -not $paste -and $kind -in @('Interrupted','Connect','Http')
                    Error = $reason; Cancelled = $kind -eq 'Cancelled'; Network = $kind -notin @('Disk','Cancelled','Other','Input') }
            }
            if ($kind -eq 'RefreshSource') { $Retry['Restart'] = $true }
        }
    } catch [Management.Automation.PipelineStoppedException] { throw }
    catch {
        return @{ Ok = $false; Error = ('下载 {0} 失败：{1}' -f $name, $_.Exception.Message); Network = $false }
    } finally {
        if ($session -and $session.Deferred) {
            # 同名文件交替取用时共享直链和重试额度，最后一次传输或失败即清除地址。
            if ($published -and $published.Ok -and $session['Remaining'] -gt 1) { $session.Remaining-- }
            else { $session.Url = '' }
        }
    }
}
