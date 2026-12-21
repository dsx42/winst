#Requires -Version 5.1

function Get-WinstCachedOverviewReady {
    <#
    .SYNOPSIS
        已下载包页面的公共前置：按实际安装包目录确定展示项 → 按需刷新版本 → 重建总览。
    .DESCRIPTION
        菜单页（Get-WinstCachedListItems）与 CLI（winst list --cached）共用同一段准备逻辑：
        只刷新有正式包或下载暂存目录的 id，随后读取缓存索引补齐版本信息；
        没有已下载包时零解析。

        `-Repair` 在刷新之后按磁盘实际校对台账，与「已装软件」「检查更新」同一口径：
        本页的「能否更新」直接读台账版本，台账过期时列表会与实际更新结果对不上。
        只在进入页面时传，动作后的重新载入不传（那些动作本身已更新台账）。

        刷新失败时会显示原因。调用方负责展示列表和处理输入。
    .OUTPUTS
        @{ Ok; Error; Warning; Items }
    #>
    param([hashtable]$Context, [switch]$Repair)

    $packageDirs = Get-WinstPackageDirectoryMap -PkgDir $Context.PkgDir -IncludeDownloadStage
    $displayIds = @($packageDirs.Keys)
    $refresh = Update-WinstDisplaySources -Context $Context -Ids $displayIds
    Write-WinstRefreshErrors -Errors $refresh.Errors

    if ($Repair -and -not [bool]((Get-WinstState -Name WinstOptions) -and (Get-WinstState -Name WinstOptions).DryRun)) {
        Write-Host '  正在读取安装记录 …' -ForegroundColor Gray
        $null = Invoke-Repair -Context $Context -Quiet -SourcesReady
    }

    return (Get-WinstCachedOverview -Context $Context -PackageDirs $packageDirs)
}
