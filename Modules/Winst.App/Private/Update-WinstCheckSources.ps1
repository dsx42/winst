#Requires -Version 5.1

function Update-WinstCheckSources {
    <#
    .SYNOPSIS
        按有效期刷新已装软件的版本信息，校对台账并补查新登记的软件；手动刷新时立即重查已装软件的来源。
    #>
    param([hashtable]$Context, [switch]$Force)

    $stateRead = Read-WinstState -InstallRoot $Context.InstallRoot
    if ($stateRead.Error -and -not $stateRead.Reset) { throw ([string]$stateRead.Error) }
    if ($stateRead.Error) { Write-Host ('  提示: {0}' -f $stateRead.Error) -ForegroundColor DarkYellow }
    $installed = $stateRead.State['Installed']

    if ($Force) {
        $refresh = Update-WinstStaleSources -Context $Context -Force -InstalledApps $installed
        Write-WinstRefreshErrors -Errors $refresh.Errors
        if (-not $refresh.Skipped -and $refresh.Refreshed -eq 0 -and $refresh.Failed -eq 0) {
            Write-Host '  没有找到已装软件对应的软件源。' -ForegroundColor DarkYellow
        }
        return $refresh
    }

    $refresh = Update-WinstStaleSources -Context $Context -OnlyIds @($installed.Keys)
    Write-WinstRefreshErrors -Errors $refresh.Errors

    $options = Get-WinstState -Name WinstOptions
    if ($options -and $options.DryRun) { return $refresh }

    Write-Host '  正在读取安装记录 …' -ForegroundColor Gray
    $null = Invoke-Repair -Context $Context -Quiet -SourcesReady

    $postStateRead = Read-WinstState -InstallRoot $Context.InstallRoot
    if ($postStateRead.Error -and -not $postStateRead.Reset) { throw ([string]$postStateRead.Error) }
    if (-not $postStateRead.Error) {
        $postIds = @(foreach ($key in $postStateRead.State['Installed'].Keys) {
            if (-not $installed.Contains($key)) { [string]$key }
        })
        if ($postIds.Count -gt 0) {
            $post = Update-WinstStaleSources -Context $Context -Quiet -OnlyIds $postIds
            $newErrors = @($post.Errors | Where-Object { $refresh.Errors -cnotcontains $_ })
            Write-WinstRefreshErrors -Errors $newErrors
            $refresh.Errors += $newErrors
            $refresh.Refreshed += [int]$post.Refreshed
            $refresh.Failed += [int]$post.Failed
            $refresh.Network = [bool]$refresh.Network -or [bool]$post.Network
        }
    }
    return $refresh
}
