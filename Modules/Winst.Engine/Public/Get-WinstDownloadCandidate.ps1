#Requires -Version 5.1

function Get-WinstDownloadCandidate {
    # 只探测原任务。已校验文件可在移动前后离线找回，交给发布流程复算摘要。
    param([string]$DestDir, [string]$FileName, $Record, $Config, [switch]$Offline)

    $candidate = @{ Ok = $false; Record = $Record }
    try {
        if (-not (Test-WinstSafePathSegment -Name $FileName)) { throw '下载记录的文件名无效' }
        $dir = Get-WinstFluxSaveDir $DestDir $FileName $Record
        $name = [string](Get-EntryValue $Record 'actualName' -Default $FileName)
        $verified = Get-EntryString $Record 'verified'
        $needsHash = $false
        if (-not $verified) {
            if ((Get-EntryString $Record 'mode') -eq 'local') { throw '本地下载尚未确认完成' }
            $needsHash = $true
            if (-not $Offline) {
                $candidate['ServiceUnavailable'] = $true
                if (-not $Record.address -or $Record.computer -ne [Environment]::MachineName) { throw '请在原计算机连接原管理服务' }
                $service = Get-WinstFluxService -Config $Config -Address $Record.address -Reconnect
                $task = Get-WinstOwnedFluxTask $service $Record $DestDir $FileName
                $candidate.Remove('ServiceUnavailable')
                if ($task) {
                    # 原任务的临时直链只供本次继续下载使用，不能附到持久化记录。
                    if (Get-EntryBool $Record 'thenPasteUrl') {
                        if (-not (Get-EntryString $Record 'hash') -and
                                $Record['transferFingerprint'] -cne (Get-WinstDownloadFingerprint $task.url)) {
                            $candidate['Restart'] = $true
                            throw '原任务直链已变化，缺少来源摘要，需重新下载'
                        }
                        if (-not (Get-EntryBool $Record 'rejected') -and $task.status -in @(0,1,2,4,5)) {
                            $candidate['ResumeUrl'] = [string]$task.url
                        }
                    }
                    if ($task.status -notin @(2,3,4)) { throw 'FluxDown 任务尚未停止写入' }
                    $name = [string]$task.fileName
                    $needsHash = $task.status -ne 3
                }
            }
            if ($needsHash -and -not (Get-EntryString $Record 'hash')) { throw '缺少可核实下载完成的来源摘要' }
        }
        if (-not (Test-WinstSafePathSegment -Name $name)) { throw '任务产物文件名无效' }
        $actual = Join-Path $dir $name
        Assert-WinstSafeWritePath -Path $actual
        $inPlace = $false
        if (-not (Test-Path -LiteralPath $actual -PathType Leaf -ErrorAction Stop)) {
            if (-not $verified) { throw '任务目录中尚无已完成文件' }
            $actual = Join-Path (Split-Path -Parent $DestDir) $FileName
            Assert-WinstSafeWritePath -Path $actual
            if (-not (Test-Path -LiteralPath $actual -PathType Leaf -ErrorAction Stop)) { throw '下载目录和缓存中均找不到已校验的文件' }
            $inPlace = $true
        }
        $candidate.Ok = $true
        $candidate.Path = $actual
        $candidate.WorkDir = $dir
        $candidate.InPlace = $inPlace
        $candidate.NeedsHash = $needsHash
    } catch {
        $candidate.Error = $_.Exception.Message
    }
    return $candidate
}
