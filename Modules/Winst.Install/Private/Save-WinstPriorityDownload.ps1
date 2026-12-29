#Requires -Version 5.1

function Save-WinstPriorityDownload {
    # 等待用户期间没有持有包锁。正式取包前重读缓存索引、原服务任务和摘要。
    param($Context, $Session)

    $lock = Enter-WinstPackageLock -PkgDir $Context.PkgDir -Id $Session.Id
    $previous = Get-WinstState -Name WinstInstallingAppIds
    try {
        $null = Set-WinstState -Name WinstInstallingAppIds -Value (@($Session.Installing) + @($Session.Id))
        $info = Initialize-WinstInstallContext -Context $Context -Plan $Session.Plan -SourceName $Session.SourceName -DownloadOnly -RequireCurrent:$Session.RequireCurrent -Quiet
        if ($info.Error) { return @{ Ok = $false; Network = $false; Error = $info.Error } }
        $file = $info.Plans[0]
        $dir = Join-WinstPath $info.PkgDir 'winst-download'
        $records = Get-WinstDownloadTaskRecords -DestDir $dir
        $changed = @{ Ok = $false; Network = $false; Error = '收集直链期间原下载任务已改变，已保留当前任务，请重新核对后重试。' }
        if ((Get-WinstDownloadTaskKey -Record $records[$file.Name]) -cne $Session.RecordKey) { return $changed }
        $transfer = Get-WinstPackageTransfer -Context $Context -Plan $info.Plan -FilePlan $file -SourceName $Session.SourceName `
            -Records $records -DestDir $dir
        if (-not $transfer.Ok) { return $transfer }
        if ($transfer.TaskKey -cne $Session.TaskKey) { return $changed }
        if (-not $transfer.NeedDownload) { return $transfer }
        if (-not $Session.Bootstrap -and (Get-WinstEngineExe -Context $Context -Id (Get-WinstDownloadEngineId))) {
            $engine = Confirm-WinstDownloadEngine -Context $Context
            if (-not $engine.Ok) {
                return @{ Ok = $false; Network = $true; Error = ('下载引擎不可用：{0}' -f $engine.Error) }
            }
        }
        return (Receive-WinstPackageFile -Context $Context -Plan $info.Plan -FilePlan $file -PkgDir $info.PkgDir `
            -Id $info.Id -SourceName $Session.SourceName -Bootstrap:$Session.Bootstrap -StageOnly `
            -Retry @{ Restart = $transfer.Restart; Attempts = 0 })
    } finally {
        $lock.Dispose()
        $null = Set-WinstState -Name WinstInstallingAppIds -Value $previous
    }
}
