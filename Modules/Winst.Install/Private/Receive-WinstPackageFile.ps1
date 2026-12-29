#Requires -Version 5.1

function Receive-WinstPackageFile {
    <#
    .SYNOPSIS
        下载文件并按失败原因刷新链接、等待重试，成功后交给缓存发布流程。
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
        if ($paste) {
            $batch = Get-WinstState -Name WinstDownloadBatch
            if ($batch -and $batch.Started) {
                $key = Get-WinstBatchFileKey -Context $Context -Plan $Plan -FilePlan $FilePlan -SourceName $SourceName -Hash $expected.Hash
                $session = $batch.Sessions[$key]
            }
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
            if ($Retry['Attempts'] -gt 0) { $attempt = '第 {0} 次重试' -f $Retry['Attempts'] }
            $summary = '[{0}] {1}（{2}）{3}耗时 {4:F1} 秒' -f $stamp, $name, $sizeText, $attempt, $timer.Elapsed.TotalSeconds
            if ($dl.Ok) {
                if (-not $Quiet) { Write-Host ('    {0}，传输完成。' -f $summary) -ForegroundColor Gray }
                break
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

        $published = Publish-WinstPackageFile -Context $Context -FilePlan $FilePlan -Plan $Plan -SourceName $SourceName -Download $dl -Expected $expected `
            -DestDir $downloadDir -StageOnly:$StageOnly -ExpectedSize $expectedSize
        return $published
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
