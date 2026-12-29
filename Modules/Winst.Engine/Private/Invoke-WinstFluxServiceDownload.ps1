#Requires -Version 5.1

function Invoke-WinstFluxServiceDownload {
    param([string]$Url, [string]$DestDir, [string]$FileName,
        [hashtable]$Headers, [string]$ProxyUrl, [string]$Version, [string]$PackageVersion, [string]$SourceName, [string]$ExpectedHash, [switch]$Restart,
        $Config, [string]$SizeText, [switch]$Quiet, [scriptblock]$OnProgress, [string]$LandingUrl)

    $path = Get-WinstFluxTaskPath $DestDir
    $record = (Get-WinstDownloadTaskRecords $DestDir)[$FileName]
    if ($record -and $record['mode'] -eq 'local') {
        # 能复用的本地文件已由发布流程处理；保留其余文件直到本次下载成功。
        Remove-WinstFluxTask $null $null $DestDir $FileName $record
        $record = $null
    }
    $id = Get-EntryString $record 'taskId'
    try {
        if ($record) {
            if (-not $record.address -or $record.computer -ne [Environment]::MachineName) { throw '请在原计算机连接原管理服务' }
            $service = Get-WinstFluxService -Config $Config -Address $record.address -Reconnect
        } else {
            $service = Get-WinstFluxService -Config $Config
        }
    } catch {
        if (-not $record) { return @{ FallbackReason = $_.Exception.Message } }
        return @{ Ok = $false; FailureKind = 'ServiceUnavailable'
            Error = ('请重新连接原 FluxDown 服务，按 ID「{0}」或恢复记录 {1} 查询任务：{2}' -f $id, $path, $_.Exception.Message) }
    }

    # 粘贴模式按中转页关联缓存。无来源摘要时，另记直链指纹以识别服务中被换过地址的任务。
    $request = [ordered]@{ proxy = $ProxyUrl; cookie = [string]$Headers['Cookie']
        referer = [string]$Headers['Referer']; agent = [string]$Headers['User-Agent'] }
    $fingerprint = Get-WinstDownloadFingerprint (ConvertTo-Json $request -Compress)
    $transferFingerprint = ''
    if ($LandingUrl) {
        $urlFingerprint = Get-WinstDownloadFingerprint $LandingUrl
        if (-not $ExpectedHash) { $transferFingerprint = Get-WinstDownloadFingerprint $Url }
    } else { $urlFingerprint = Get-WinstDownloadFingerprint $Url }

    $task = $null
    $polling = $false
    $magnet = ([uri]$Url).Scheme -eq 'magnet'
    $saveDir = $DestDir
    try {
        if ($record) {
            $saveDir = Get-WinstFluxSaveDir $DestDir $FileName $record
            $task = Get-WinstOwnedFluxTask $service $record $DestDir $FileName
            $sameVersion = (Get-EntryString $record 'version') -ceq $Version -and
                (-not $record.ContainsKey('packageVersion') -or (Get-EntryString $record 'packageVersion') -ceq $PackageVersion) -and
                (-not $record.ContainsKey('sourceName') -or (Get-EntryString $record 'sourceName') -ceq $SourceName)
            $sameHash = (Get-EntryString $record 'hash') -eq $ExpectedHash
            $sameIdentity = $ExpectedHash -and $sameVersion -and $sameHash
            $rebuild = $Restart -or (Get-EntryBool $record 'rejected') -or
                ((Get-EntryBool $record 'thenPasteUrl') -ne [bool]$LandingUrl)
            if ($LandingUrl -and $task) {
                # 换链时不能用旧任务中缺失的来源、版本或空摘要推断文件相同。
                $changed = $task.url -cne $Url -or $record['urlFingerprint'] -cne $urlFingerprint -or
                    ($transferFingerprint -and $record['transferFingerprint'] -cne $transferFingerprint)
                if (-not $record.ContainsKey('sourceName') -or -not $record.ContainsKey('packageVersion') -or
                    -not $record.ContainsKey('version') -or ($changed -and -not $sameIdentity)) { $rebuild = $true }
            } elseif ($task -and $task.url -cne $Url -and -not $sameIdentity -and -not $rebuild) {
                return @{ Ok = $false; FailureKind = 'RefreshSource'; Error = '下载地址已改变，需重新解析来源以确认文件身份' }
            }
            $missingFile = $false
            if ($task -and $task.status -eq 3) {
                if (-not (Test-WinstSafePathSegment -Name $task.fileName)) { throw '任务产物文件名无效' }
                $missingFile = -not (Test-Path -LiteralPath (Join-Path $saveDir $task.fileName) -PathType Leaf)
            }
            if (-not $task -or $missingFile -or $rebuild -or -not $sameVersion -or -not $sameHash) {
                Remove-WinstFluxTask $service $task $DestDir $FileName $record
                return Invoke-WinstFluxServiceDownload @PSBoundParameters
            }
        }
        $resume = [bool]$task
        if (-not $task) {
            $workId = [guid]::NewGuid().ToString('N')
            $saveDir = Join-Path $DestDir $workId
            Assert-WinstSafeWritePath -Path $saveDir -Directory
            $null = New-Item -ItemType Directory -Path $saveDir -ErrorAction Stop
            $record = @{ sourceName = $SourceName; packageVersion = $PackageVersion; urlFingerprint = $urlFingerprint
                workId = $workId; computer = [Environment]::MachineName; address = $service.Address
                taskId = ''; magnet = $magnet; version = $Version; hash = $ExpectedHash; request = $fingerprint }
            if ($LandingUrl) { $record['thenPasteUrl'] = $true }
            if ($transferFingerprint) { $record['transferFingerprint'] = $transferFingerprint }
            Set-WinstDownloadTaskRecord $DestDir $FileName $record
            $extra = @{}
            if ($Headers['Referer']) { $extra['Referer'] = [string]$Headers['Referer'] }
            $body = @{ url = $Url; saveDir = $saveDir; fileName = $FileName; startPaused = $true
                headers = $extra; cookies = [string]$Headers['Cookie']; userAgent = [string]$Headers['User-Agent']; proxyUrl = $ProxyUrl }
            $created = Invoke-WinstFluxApi $service POST 'tasks' $body
            $reason = Get-EntryString $created 'FallbackReason'
            if ($reason) {
                Remove-WinstFluxTask $service $null $DestDir $FileName $record
                return @{ FallbackReason = $reason }
            }
            $id = Get-EntryString $created 'taskId'
            if (-not $id) { throw '创建任务后未收到 ID，请在 FluxDown 核对下载目录' }
            $record.taskId = $id
            Set-WinstDownloadTaskRecord $DestDir $FileName $record
            $task = Get-WinstOwnedFluxTask $service $record $DestDir $FileName
            if (-not $task) { throw '未找到刚创建的任务' }
        }

        $id = [string]$task.taskId
        if (-not $record.taskId -or -not $record.ContainsKey('packageVersion') -or
                -not $record.ContainsKey('sourceName') -or -not $record['urlFingerprint'] -or
                ($LandingUrl -and $record['urlFingerprint'] -cne $urlFingerprint)) {
            $record.taskId = $id
            $record['packageVersion'] = $PackageVersion
            $record['sourceName'] = $SourceName
            $record['urlFingerprint'] = if ($LandingUrl) { $urlFingerprint } else { Get-WinstDownloadFingerprint $task.url }
            Set-WinstDownloadTaskRecord $DestDir $FileName $record
        }
        Write-WinstDownloadStart $FileName $SizeText 'FluxDown 桌面服务' -Resume:$resume -Quiet:$Quiet
        $route = 'tasks/' + $id
        $grace = 0
        $failedBytes = $null
        if ($task.status -ne 3) {
            $changeUrl = $task.url -cne $Url
            $edit = $record.request -cne $fingerprint
            if (($changeUrl -or $edit) -and $task.status -notin @(2,4)) {
                $task = Suspend-WinstFluxTask $service $route
            }
            if ($changeUrl) {
                $null = Invoke-WinstFluxApi $service PUT ($route + '/url') @{ url = $Url }
                $record.urlFingerprint = $urlFingerprint
            }
            if ($edit) {
                Set-WinstFluxTaskRequest $service $id $Headers $ProxyUrl
                $record.request = $fingerprint
            }
            if ($edit -or $changeUrl) { Set-WinstDownloadTaskRecord $DestDir $FileName $record }
            $polling = $true
            if ($task.status -in @(2,4)) {
                if ($task.status -eq 4) { $failedBytes = Get-EntryValue $task 'downloadedBytes' }
                $grace = 4
                $null = Invoke-WinstFluxApi $service PUT ($route + '/continue')
            }
        }
        while ($true) {
            # 首次采样保留续传起点，后续复用同一次轮询，不另外查询服务。
            if ($OnProgress) {
                try {
                    $received = Get-EntryValue $task 'downloadedBytes'
                    $total = Get-EntryValue $task 'totalBytes'
                    $status = $null
                    if ($magnet) {
                        # 数字状态 5 只表示准备中，不能据此判断正在获取磁力元数据。
                        if ($task.status -eq 'Metadata') { $status = 'Metadata' }
                        if (-not $total -and -not $received) { $received = $null }
                    }
                    $null = & $OnProgress $received $total $status
                } catch { $OnProgress = $null }
            }
            if ($task.status -eq 3) { break }
            Start-Sleep -Milliseconds 500
            $task = Get-WinstOwnedFluxTask $service $record $DestDir $FileName
            if (-not $task) { throw '原任务在下载中被删除' }
            if ($grace -gt 0 -and $task.status -in @(2,4)) {
                $grace--
                continue
            }
            $grace = 0
            if ($task.status -in @(2,3,4)) { $polling = $false }
            if ($task.status -eq 2) {
                return @{ Ok = $false; FailureKind = 'Cancelled'; Error = ('FluxDown 任务 {0} 已暂停' -f $id) }
            }
            if ($task.status -eq 4) {
                $received = Get-EntryValue $task 'downloadedBytes'
                if ($null -ne $failedBytes -and $null -ne $received -and $received -le $failedBytes) {
                    # 原任务续传后再次失败且无进展，下次取包时重建。
                    $record['rejected'] = $true
                    Set-WinstDownloadTaskRecord $DestDir $FileName $record
                }
                $statusCode = 0
                $kind = Get-WinstFluxFailureKind -StatusCode ([ref]$statusCode) -Message (Get-EntryString $task 'errorMessage') -ReceivedBytes ([long]$received)
                if ($LandingUrl -and $statusCode -in @(400,401,403,404,410) -and -not $record['rejected']) {
                    $record['rejected'] = $true
                    Set-WinstDownloadTaskRecord $DestDir $FileName $record
                }
                return @{ Ok = $false; FailureKind = $kind; StatusCode = $statusCode; Error = ('FluxDown 任务 {0} 下载失败（{1}），可在服务中查看详情' -f $id, $kind) }
            }
            if ($task.status -notin @(0,1,3,5) -and -not ($magnet -and $task.status -eq 'Metadata')) {
                throw '服务返回未知的任务状态'
            }
        }
        $polling = $false
        if (-not (Test-WinstSafePathSegment -Name $task.fileName)) { throw '任务产物文件名无效' }
        $actual = Join-Path $saveDir $task.fileName
        Assert-WinstSafeWritePath -Path $actual
        if (-not (Test-Path -LiteralPath $actual -PathType Leaf)) { throw '任务目录中缺少已完成的文件' }
        return @{ Ok = $true; Path = $actual; WorkDir = $saveDir; FileName = $FileName; Record = $record }
    } catch [Management.Automation.PipelineStoppedException] {
        throw
    } catch {
        $polling = $false
        $kind = 'Other'
        if ($_.Exception -is [Net.WebException]) { $kind = 'ServiceUnavailable' }
        return @{ Ok = $false; FailureKind = $kind
            Error = ('FluxDown 任务 {0} 未能完成，可按下载路径 {1} 查询：{2}' -f $id, (Join-Path $saveDir $FileName), $_.Exception.Message) }
    } finally {
        # Ctrl+C 中断轮询时暂停原任务。即使失联，也保留 ID 供下一次查询。
        if ($polling -and $id) {
            try { $null = Suspend-WinstFluxTask $service $route }
            catch { Write-Warning ('请在 FluxDown 核对任务 {0} 是否已暂停：{1}' -f $id, $_.Exception.Message) }
        }
    }
}
