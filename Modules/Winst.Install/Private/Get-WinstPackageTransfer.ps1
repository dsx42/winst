#Requires -Version 5.1

function Test-WinstPendingDownload {
    param($Records, [string]$DestDir, [string]$Name)

    if ($Records.Contains($Name)) { return $true }
    if (-not $Name -or -not (Test-Path -LiteralPath $DestDir -PathType Container)) { return $false }
    $failed = Join-WinstPath (Join-WinstPath (Join-WinstPath $DestDir '.local') $Name) 'failed'
    return (Test-Path -LiteralPath $failed -PathType Container)
}

function Get-WinstDownloadTaskKey {
    # 等待用户期间可能有其它进程接管或更换任务。只记录身份与请求指纹。
    param($Record, [string]$ResumeUrl)

    if (-not $Record) { return '' }
    $task = $Record['workId'], $Record['taskId'], $Record['address'], $Record['request'], $Record['urlFingerprint'],
        $Record['transferFingerprint'], $Record['rejected'], $Record['verified'], $Record['sourceName'], $Record['packageVersion'],
        $Record['version'], $Record['hash'], $Record['thenPasteUrl'], $ResumeUrl -join [char]0
    return Get-WinstDownloadFingerprint -Text $task
}

function Get-WinstPackageTransfer {
    # 在包锁内只核对缓存和原任务。已完成但未登记的文件留到执行时按原流程发布。
    param($Context, $Plan, $FilePlan, [string]$SourceName, $Records, [string]$DestDir)

    $name = $FilePlan.Name
    $result = @{ Ok = $true; NeedDownload = $false; ResumeUrl = ''; TaskKey = ''; Restart = $false; NeedEngine = $false }
    if (-not $name -or -not $FilePlan.Target -or -not $FilePlan.Url) {
        return @{ Ok = $false; Network = $false; Error = '下载信息不完整（文件名不合法或地址为空）' }
    }
    if ($FilePlan['KeepCachedMain']) { return $result }
    if ($Records.Contains($name)) {
        $record = $Records[$name]
        $check = Restore-WinstPackageFile -Context $Context -FilePlan $FilePlan -Plan $Plan -SourceName $SourceName `
            -Record $record -DestDir $DestDir -CheckOnly
        $result.ResumeUrl = [string]$check['ResumeUrl']
        $result.TaskKey = Get-WinstDownloadTaskKey -Record $record -ResumeUrl $result.ResumeUrl
        if ($check.Ok) { return $result }
        if ($check.Action -eq 'Inspect') { return $check }
        $result.Restart = $check.Action -eq 'Redownload'
        $result.NeedEngine = $record['mode'] -eq 'local' -or $result.Restart
    } elseif ($FilePlan.ValidationError) {
        return @{ Ok = $false; Network = [bool]$FilePlan.ValidationNetwork; Error = ('{0} 无法验证缓存：{1}' -f $name, $FilePlan.ValidationError) }
    } elseif (-not $FilePlan.NeedDownload -and -not (Test-WinstPendingDownload -Records $Records -DestDir $DestDir -Name $name)) {
        return $result
    } else { $result.NeedEngine = $true }
    $result.NeedDownload = $true
    return $result
}
