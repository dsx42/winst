#Requires -Version 5.1

function Invoke-WinstInstallTarget {
    <#
    .SYNOPSIS
        按已确认的参数准备或执行一个目标。依赖采用同一来源和顺序，执行时重新核对台账与缓存。
    #>
    param([hashtable]$Context, [hashtable]$Target, [switch]$Prepare)

    $parameters = $Target.Parameters
    $id = Get-EntryString $parameters.Plan 'id'
    $previous = Get-WinstState -Name WinstInstallingAppIds
    $null = Set-WinstState -Name WinstInstallingAppIds -Value ($previous + @($id))
    try {
        if (-not $parameters.DownloadOnly -and $id -cne 'winst') {
            $self = Confirm-WinstSelf -Context $Context -Prepare:$Prepare
            if ($Prepare) { Add-WinstTargetDownloads -Target $Target -Planned $self -Tool }
        }

        foreach ($step in $Target.Dependencies) {
            if (-not $Prepare) {
                # 同一依赖可能已经随前一个目标安装或更新。
                if (-not $parameters.DownloadOnly) {
                    $state = (Read-WinstState -InstallRoot $Context.InstallRoot).State
                    $ledger = Get-WinstInstalledApp -State $state -Id $step.Entry.Plan.id
                    if (-not (Get-WinstDependencyAction -Entry $step.Entry -Ledger $ledger)) { continue }
                }
                Write-Host ('  依赖: 正在处理「{0}」（{1}）…' -f $step.Name, $step.ActionText) -ForegroundColor Gray
            }
            $dependency = Invoke-WinstAppInstall -Context $Context -Plan $step.Entry['Plan'] -SourceName $step.Entry['Source'] `
                -Prepare:$Prepare -DownloadOnly:$parameters.DownloadOnly -KillRunning:$parameters.KillRunning `
                -FilesOnly:$parameters.FilesOnly -ForceSystemItems:$parameters.ForceSystemItems
            if ($dependency.Cancelled -or (-not $dependency.Ok -and -not $dependency.Skipped)) {
                $reason = [string]$dependency.Error
                if (-not $reason) { $reason = [string]$dependency.Message }
                if (-not $reason) { $reason = '未知原因' }
                $reason = ('依赖「{0}」未完成（{1}），已跳过「{2}」。' -f $step.Name, $reason, $id)
                $dependency.Error = $reason
                $dependency.Message = $reason
                return $dependency
            }
            if ($Prepare) { Add-WinstTargetDownloads -Target $Target -Planned $dependency }
            else { Write-WinstInstallTargetResult -Install $dependency }
        }

        $install = Invoke-WinstAppInstall -Context $Context @parameters -Prepare:$Prepare
        # 已知版本在收集直链前确认重装。包内取版只能在取包后决定，仍复用本批已校验的文件。
        if ($install.Skipped -and $Target.AskReinstall) {
            $Target.AskReinstall = $false
            Write-Host ('  已跳过：{0}' -f $install.Message) -ForegroundColor DarkYellow
            if (Read-WinstConfirm -Prompt '  是否强制重装（忽略上面的检查，覆盖安装）？(y/N)' -Default 'n') {
                $parameters.Force = $true
                $parameters.CompanionOnly = $false
                $install = Invoke-WinstAppInstall -Context $Context @parameters -Prepare:$Prepare
            } else {
                $Target['SkipReason'] = [string]$install.Message
            }
        }
        if ($Prepare) { Add-WinstTargetDownloads -Target $Target -Planned $install }
        return $install
    } finally {
        $null = Set-WinstState -Name WinstInstallingAppIds -Value $previous
    }
}
