#Requires -Version 5.1

function Get-WinstDeferredTransfer {
    # 已持有包锁。先核对共享任务位置，再按当前来源和摘要找回本次允许使用的直链。
    param($Context, $Plan, $FilePlan, [string]$SourceName, $Records, [string]$DestDir, $Group)

    $name = $FilePlan.Name
    if ($Group.Error) { return @{ Ok = $false; Network = $false; Error = $Group.Error } }
    $changed = @{ Ok = $false; Network = $false; Error = ('{0} 的原下载任务已改变，已保留当前任务，请重新核对后重试。' -f $name) }
    if ((Get-WinstDownloadTaskKey -Record $Records[$name]) -cne $Group.RecordKey) { return $changed }

    $result = @{ Ok = $true; Session = $null; Retry = $null }
    if (-not $FilePlan.NeedDownload -or -not (Get-EntryBool $FilePlan.Decl 'thenPasteUrl')) { return $result }
    $expected = Get-WinstExpectedHash -Context $Context -FileName $name -FileDecl $FilePlan.Decl -IgnoreCachedHash
    if (-not $expected.Ok) { return $expected }
    $key = Get-WinstBatchFileKey -Context $Context -Plan $Plan -FilePlan $FilePlan -SourceName $SourceName -Hash $expected.Hash
    $session = $Group.Sessions[$key]
    if (-not $session) { return $result }
    if ($session.Failure) { return $session.Failure }

    $FilePlan['ResolvedChecksum'] = $expected
    $transfer = Get-WinstPackageTransfer -Context $Context -Plan $Plan -FilePlan $FilePlan -SourceName $SourceName `
        -Records $Records -DestDir $DestDir
    if (-not $transfer.Ok) { return $transfer }
    if ($transfer.TaskKey -cne $session.TaskKey) { return $changed }
    if ($transfer.NeedDownload) {
        $result.Session = $session
        $result.Retry = @{ Restart = $transfer.Restart }
    }
    return $result
}
