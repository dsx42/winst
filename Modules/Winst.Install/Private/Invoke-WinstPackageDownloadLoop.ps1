#Requires -Version 5.1

function Invoke-WinstPackageDownloadLoop {
    <#
    .SYNOPSIS
        按清单逐个校验、复用或替换缓存包，并将已完成文件及主包版本写入索引。
    #>
    param([hashtable]$Context, $Plan, $Plans, [string]$PkgDir, [string]$Id, [string]$DisplayName,
        [string]$SourceName, [switch]$Offline, [switch]$Quiet, [switch]$Bootstrap, $PrevEntry, [switch]$Inspect)

    $batch = Get-WinstState -Name WinstDownloadBatch
    $deferred = $null
    if ($batch -and $batch.Started) { $deferred = $batch.Deferred[$Id] }
    $downloadedNames = @()
    $retries = @{}
    $shownReasons = New-WinstOrdinalDictionary -IgnoreCase
    $downloadDir = Join-WinstPath $PkgDir 'winst-download'
    $ensureExtractEngine = -not $Inspect -and -not $Offline -and -not $Bootstrap
    $Bootstrap = $Bootstrap -or ($Id -ceq (Get-WinstDownloadEngineId))
    $engineChecked = $false
    $originalPlan = $Plan
    $keepCachedMain = [bool]$Plans[0]['KeepCachedMain']
    if (-not $SourceName) { $SourceName = Get-EntryString -Entry $Plan -Key 'manifestOrigin' }
    :downloadPlan while ($true) {
        $records = Get-WinstDownloadTaskRecords -DestDir $downloadDir
        foreach ($file in $Plans) {
            if ($file['KeepCachedMain']) { continue }
            if (Test-WinstPendingDownload -Records $records -DestDir $downloadDir -Name $file.Name) {
                $file['NeedDownload'] = $true
            }
        }
        $planNames = @($Plans | ForEach-Object { $_['Name'] })
        if (-not $Inspect -and -not $Offline) {
            foreach ($oldName in $records.Keys) {
                if ($oldName -notin $planNames) {
                    $null = Remove-WinstObsoleteDownloadRecord -DestDir $downloadDir -FileName $oldName -Record $records[$oldName] -Config $Context.Config
                }
            }
        }
        $version = Get-EntryString -Entry $PrevEntry -Key 'version'
        $fromPackage = Get-EntryBool -Entry $Plan -Key 'versionFromPackage'

        $versionInput = $null
        if ($fromPackage -and (-not $version -or $Plans[0]['NeedDownload'])) {
            $versionInput = Get-WinstPackageVersionInput -Plan $Plan
            if (-not $versionInput -or $versionInput.Index -ge $Plans.Count) {
                return @{ Ok = $false; Error = '未找到有效的包内取版文件'; Network = $false }
            }
        }
        $order = @(0..($Plans.Count - 1))
        # 新主包需要新版取版附件时，先换附件，确保中断后不会从旧附件补读新主包版本。
        if ($versionInput -and $versionInput.Index -gt 0 -and $Plans[$versionInput.Index]['NeedDownload']) {
            $hasOldInput = Test-Path -LiteralPath $Plans[$versionInput.Index]['Target'] -PathType Leaf
            if (-not $version -and $hasOldInput -and (Test-Path -LiteralPath $Plans[0]['Target'] -PathType Leaf)) {
                # 先登记旧主包，避免只换了取版附件就中断时，下次把新附件的版本补给旧主包。
                try {
                    $version = Read-WinstPackageVersion -Context $Context -Plan $Plan -PkgDir $PkgDir -InputName $versionInput.Name `
                        -Quiet:$Quiet -EnsureExtractEngine:$ensureExtractEngine
                } catch {
                    if (-not $Plans[0]['NeedDownload']) { return @{ Ok = $false; Error = $_.Exception.Message; Network = $false } }
                    Write-Verbose ('旧附件无法补读版本，将先替换主包，再从新附件取版。{0}' -f $_.Exception.Message)
                }
                if ($version -and $Plans[0]['NeedDownload']) {
                    Save-WinstCacheIndex -PkgDir $Context.PkgDir -UpdateIds @($Id) -Update {
                        param($index)
                        if ($index.Contains($Id)) { $index[$Id]['version'] = $version }
                        else { Set-WinstCacheIndexEntry -Index $index -Id $Id -Version $version -Files @($planNames[0], $versionInput.Name) }
                    }
                }
                if (-not $Plans[0]['NeedDownload']) { $versionInput = $null }
            }
            if ($Plans[0]['NeedDownload'] -and $hasOldInput -and $version) {
                $order = @($versionInput.Index) + @($order -ne $versionInput.Index)
            }
        }
        $mainReady = $false
        $options = Get-WinstState -Name WinstOptions
        foreach ($fileSeq in $order) {
            $filePlan = $Plans[$fileSeq]
            $url = [string]$filePlan['Url']
            $name = [string]$filePlan['Name']
            $target = [string]$filePlan['Target']
            if (-not $name -or -not $target -or -not $url) {
                return @{ Ok = $false; Error = ('下载信息不完整（{0}）' -f $DisplayName); Network = $false }
            }
            # refresh 取值写错之类只在 --verbose 提示，不占正常输出
            if ($filePlan['Notice'] -and $options -and $options.Verbose) {
                Write-Host ('  [verbose] {0}' -f [string]$filePlan['Notice']) -ForegroundColor DarkGray
            }
            # Hint：拿不到校验器时「本次按已缓存处理」这类必须让用户看见的一行
            if ($filePlan['Hint'] -and -not $Quiet) {
                Write-Host ('    提示: {0}' -f [string]$filePlan['Hint']) -ForegroundColor DarkYellow
            }

            if ($filePlan['ValidationError'] -and -not $records.Contains($name)) {
                return @{ Ok = $false; Error = ('{0} 无法验证缓存：{1}' -f $name, $filePlan['ValidationError']); Network = [bool]$filePlan['ValidationNetwork'] }
            }

            $received = $null
            $refreshChecksum = $false
            $group = $null
            $session = $null
            if ($deferred -and -not $filePlan['KeepCachedMain']) {
                $group = $deferred[$name]
                if ($group) {
                    $transfer = Get-WinstDeferredTransfer -Context $Context -Plan $Plan -FilePlan $filePlan -SourceName $SourceName `
                        -Records $records -DestDir $downloadDir -Group $group
                    if (-not $transfer.Ok) { return $transfer }
                    $session = $transfer.Session
                    if ($session) { $retries[$fileSeq] = $transfer.Retry }
                }
            }
            if (-not $session -and -not $filePlan['KeepCachedMain'] -and $records.Contains($name)) {
                $received = Restore-WinstPackageFile -Context $Context -FilePlan $filePlan -Plan $Plan -SourceName $SourceName `
                    -Record $records[$name] -DestDir $downloadDir -Offline:$Offline
                if (-not $received.Ok) {
                    # 会话失效时先重新取址，再按新计划检查原任务。仅检查模式不能发起下载。
                    $refreshChecksum = $received.Action -eq 'Refresh'
                    if (($Inspect -and -not $refreshChecksum) -or $received.Action -in @('Move','Register','Inspect') -or $Offline) {
                        $received['Changed'] = $downloadedNames.Count -gt 0
                        return $received
                    }
                    if (-not $retries.ContainsKey($fileSeq)) {
                        $retries[$fileSeq] = @{ Attempts = 0; Refresh = $true; Restart = $received.Action -eq 'Redownload' }
                    }
                    $received = $null
                }
            }
            if ($filePlan['NeedDownload'] -and -not $received) {
                if ($Inspect -and -not $refreshChecksum) {
                    return @{ Ok = $false; Changed = $downloadedNames.Count -gt 0; Network = $false
                        Action = 'Redownload'; Error = ('{0} 未下载完成。' -f $name) }
                }
                if ($Offline) {
                    $offlineError = ('离线缺包：{0} 的安装包不在缓存里。请在联网机器上刷新缓存（bundle pack / update --download-only）后重试。' -f $DisplayName)
                    if ($Id -ieq 'winst') {
                        $offlineError = ('离线缺包：{0} 的安装包不在缓存里。离线安装 winst 自身请用 winst install winst --from <winst.zip 或已解压目录>。' -f $DisplayName)
                    }
                    if (Test-Path -LiteralPath $target -PathType Leaf) {
                        $offlineError = ('离线缓存无法验证：{0} 的现有安装包未通过当前完整性规则；文件已保留，请在联网机器上刷新缓存后重试。' -f $DisplayName)
                    }
                    return @{
                        Ok = $false; Network = $true
                        Error = $offlineError
                    }
                }
                # 刷新来源会重建下载计划，同一文件的下载原因未变时只提示一次。
                $reason = $filePlan['Reason']
                if (-not $Quiet -and $reason -and $shownReasons[$name] -cne $reason) {
                    Write-Host ('    {0}: {1}' -f $name, $reason) -ForegroundColor DarkYellow
                    $shownReasons[$name] = $reason
                }
                if (-not $retries.ContainsKey($fileSeq)) { $retries[$fileSeq] = @{ Attempts = 0 } }
                if (-not $refreshChecksum -and -not (Get-EntryBool $filePlan.Decl 'thenPasteUrl') -and -not $Bootstrap -and -not $engineChecked -and (Get-WinstEngineExe -Context $Context -Id (Get-WinstDownloadEngineId))) {
                    $engine = Confirm-WinstDownloadEngine -Context $Context -Quiet:$Quiet
                    if (-not $engine.Ok) {
                        return @{ Ok = $false; Error = ('下载引擎不可用：{0}' -f $engine.Error); Network = $true }
                    }
                    $engineChecked = $true
                }
                $received = Receive-WinstPackageFile -Plan $Plan -Retry $retries[$fileSeq] -Context $Context -FilePlan $filePlan -FileSeq $fileSeq -PkgDir $PkgDir `
                    -Id $Id -SourceName $SourceName -Bootstrap:$Bootstrap -Quiet:$Quiet -RefreshOnly:$refreshChecksum
                if ($received['RefreshPlan']) {
                    $Plan = $received.RefreshPlan
                    $read = Read-WinstCacheIndex -PkgDir $Context.PkgDir -Ids @($Id)
                    $PrevEntry = $read.Index[$Id]
                    $Plans = @(Get-WinstPackageFilePlans -Context $Context -Index $read.Index -Id $Id -Files $Plan.download.files `
                        -ManifestOrigin $SourceName -Browser:(Get-EntryBool $Plan.download 'browser') -RequireCurrent `
                        -ResolvedChecksums @{ $fileSeq = $received.ResolvedChecksum })
                    Use-WinstBatchDownloads -Context $Context -Plan $Plan -Plans $Plans -SourceName $SourceName -PrevEntry $PrevEntry
                    if ($keepCachedMain) {
                        if ($Plans[0].NeedDownload -or $Plans[0].Name -cne $planNames[0]) {
                            return @{ Ok = $false; Network = $false; Error = '刷新附件后主包计划已变化，已停止仅附件更新。' }
                        }
                        $Plans[0]['KeepCachedMain'] = $true
                    }
                    # 初次补取会话地址时可按清单判据复用点击取址文件；传输重试仍重新取包。
                    if ($retries[$fileSeq]['Attempts'] -gt 0 -or $retries[$fileSeq]['Restart'] -or
                            -not (Get-EntryBool -Entry $Plans[$fileSeq]['Decl'] -Key 'urlFromClick')) {
                        $Plans[$fileSeq]['NeedDownload'] = $true
                    }
                    continue downloadPlan
                }
                if (-not $received.Ok) {
                    if ($session) {
                        $session.Failure = $received
                        if (-not $received['Cancelled']) { $batch.RetryIds[$Id] = $true }
                    }
                    return $received
                }
            }
            if ($received) {
                $downloadedNames += $name
                if (-not $Quiet -and $filePlan['ExpectedHash']) {
                    Write-Host ('    {0} 的 {1} 摘要校验通过。' -f $name, $filePlan['ExpectedAlgorithm']) -ForegroundColor Gray
                }
            }

            if ($fileSeq -eq 0) {
                $mainReady = $true
                if ($filePlan['NeedDownload']) {
                    $version = ''
                    if (-not $fromPackage) { $version = Get-EntryString -Entry $Plan -Key 'version' }
                }
            }
            try {
                try {
                    # 取版文件若已通过复用判定，主包就绪时即可登记；需下载的附件则等该文件到手。
                    if ($mainReady -and $versionInput -and
                            (-not $Plans[$versionInput.Index]['NeedDownload'] -or $downloadedNames -contains $versionInput.Name)) {
                        $version = Read-WinstPackageVersion -Context $Context -Plan $Plan -PkgDir $PkgDir -InputName $versionInput.Name `
                            -Quiet:$Quiet -EnsureExtractEngine:$ensureExtractEngine
                        $versionInput = $null
                    }
                } finally {
                    Update-WinstPackageCacheIndex -Context $Context -Id $Id -FilePlan $filePlan -PlanNames $planNames `
                        -Version $version -Downloaded:($filePlan['NeedDownload']) -Complete:($fileSeq -eq $order[-1])
                }
            } catch {
                return @{ Ok = $false; Changed = [bool]$received; Action = 'Register'; Error = ('{0} 缓存登记失败：{1}' -f $name, $_.Exception.Message); Network = $false }
            }
            if ($received) {
                if (-not $Quiet) { Write-Host ('    {0} 已登记到缓存。' -f $name) -ForegroundColor Gray }
                try { Complete-WinstPackageDownload -Download $received.Download -DestDir $downloadDir }
                catch {
                    $message = ('{0} 已存入缓存，清理下载记录失败：{1}' -f $name, $_.Exception.Message)
                    if ($group) { $group.Error = $message }
                    return @{ Ok = $false; Changed = $true; Network = $false; Action = 'Register'; Error = $message }
                }
                if ($batch -and $batch.Started) {
                    $key = Get-WinstBatchFileKey -Context $Context -Plan $Plan -FilePlan $filePlan -SourceName $SourceName -Hash $filePlan.ExpectedHash
                    $batch.Published[$key] = $filePlan.IndexHash
                    # 只有登记和清理全部成功，后续同名会话才能预期原任务已不存在。
                    if ($group) {
                        $group.RecordKey = ''
                        foreach ($next in $group.Sessions.Values) { $next.TaskKey = '' }
                    }
                }
            }
        }

        try {
            if (Test-Path -LiteralPath $downloadDir -PathType Container) {
                if (-not $keepCachedMain) {
                    $null = Remove-WinstReplacedDownloadFiles -DestDir $downloadDir -Config $Context.Config -FileNames $planNames -Offline:$Offline
                }
                Clear-WinstEmptyDownloadStage -PkgDir $PkgDir -DownloadComplete:(-not $keepCachedMain)
            }
        }
        catch {
            return @{ Ok = $false; Network = $false
                Error = ('文件已就绪：{0}。下载目录清理失败（{1}）：{2}' -f (($Plans | ForEach-Object { $_['Target'] }) -join '、'), (Join-WinstPath $PkgDir 'winst-download'), $_.Exception.Message) }
        }
        $mainFile = $Plans[0]
        $confirmedClick = -not $Offline -and -not $mainFile['NeedDownload'] -and
            ($mainFile['CheckedAt'] -or $mainFile['ExpectedHash']) -and (Get-EntryBool -Entry $mainFile['Decl'] -Key 'urlFromClick')
        if ($fromPackage -and ($downloadedNames -contains $mainFile['Name'] -or $confirmedClick)) {
            Update-WinstLockAfterPackageCheck -Context $Context -SourceName $SourceName -OriginalPlan $originalPlan -Plan $Plan -MainFile $mainFile
        }
        return @{ Ok = $true; Names = @($downloadedNames | Where-Object { $planNames -contains $_ } | Select-Object -Unique)
            Version = $version; Plan = $Plan; Plans = $Plans }
    }
}
