#Requires -Version 5.1

function Add-WinstToolDownload {
    <#
    .SYNOPSIS
        为引擎或自身引导、更新预先登记下载需求。准备不占用进程内的自动更新检查次数。
    .OUTPUTS
        返回工具的文件计划和直链会话键。共享工具的目标复用同一份准备结果。
    #>
    param([hashtable]$Context, [string]$Id, [switch]$Installed)

    if ((Get-WinstState -Name WinstInstallingAppIds) -ccontains $Id) { return }
    $batch = Get-WinstState -Name WinstDownloadBatch
    if (-not $batch.PasteIds.Contains($Id)) { return }
    $prepared = $batch.PreparedTools
    if ($prepared.Contains($Id)) { return $prepared[$Id] }
    $prepared[$Id] = $null
    try {
        if ($Installed) {
            if ((Get-WinstState -Name WinstEngineUpdateChecked).ContainsKey($Id)) { return }
            $update = Get-WinstToolUpdate -Context $Context -Id $Id
            if (-not $update) { return }
            $resolved = $update.Resolved
        } elseif ($Id -ceq 'winst') {
            $resolved = Get-WinstManifestAppPlan -Context $Context -Id $Id -PreferSource (Get-WinstOfficialManifestName)
        } else {
            if ($Id -ceq (Get-WinstDownloadEngineId) -and (Test-WinstFluxService -Config $Context.Config)) { return }
            $resolved = Resolve-WinstEnginePlan -Context $Context -Id $Id
        }
        if (-not $resolved.Ok) { throw $resolved.Error }
        $packageLock = Enter-WinstPackageLock -PkgDir $Context.PkgDir -Id $Id
        try {
            $planned = Invoke-WinstBootstrapDownload -Context $Context -Plan $resolved.Plan -SourceName $resolved.Source -Prepare -Quiet
            if (-not $planned.Ok) { throw $planned.Error }
            $prepared[$Id] = $planned
            return $planned
        } finally {
            $packageLock.Dispose()
        }
    } catch [Management.Automation.PipelineStoppedException] { throw }
    catch {
        # 自动更新失败时可继续用已有程序；引导是否必需由执行阶段再次判断。
        Write-Host ('  {0} 下载准备失败：{1}' -f $Id, $_.Exception.Message) -ForegroundColor DarkYellow
    }
}
