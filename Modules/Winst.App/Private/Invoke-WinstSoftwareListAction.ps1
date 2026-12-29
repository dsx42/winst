#Requires -Version 5.1

function Get-WinstListActionView {
    # 列表重载后根据当前条目重新计算，菜单和动作检查共用。
    param($Item)

    $target = [string]$Item['BestVersion']
    if ((Get-WinstRowRemoteFreshState -Row $Item['Row']) -ieq 'changed') {
        $target = Get-WinstRemoteFreshTargetText -Fresh 'changed'
    }
    return @{
        Item          = $Item
        PackageTarget = $target
        IsDownload    = [string]$Item['Type'] -eq 'download'
        CanUpdate     = $Item['Installed'] -and [string]$Item['InstalledUpdateState'] -eq 'update'
    }
}

function Invoke-WinstListItemInstall {
    param([hashtable]$Context, $Row)

    $target = New-WinstInstallTarget -Context $Context -Row $Row
    Invoke-WinstInstallBatch -Context $Context -Targets @($target)
    if ($target.Result.Error -and -not $target.Result.FailureShown) {
        Write-Host ('  失败: {0}' -f $target.Result.Error) -ForegroundColor Red
    }
}

function Invoke-WinstSoftwareListAction {
    <#
    .SYNOPSIS
        执行软件列表里的一个动作（i / p / u / d / x / s）。
    .OUTPUTS
        [bool] 是否执行了动作（需要重新载入列表）
    #>
    param([hashtable]$Context, $View, [string]$Text)

    $Item = $View.Item
    $id = [string]$Item['Id']

    if ($Text -eq 'i') {
        if ($Item['Installed']) {
            Write-Host '  这个软件已经装在这台电脑上了，可用 u) 更新。' -ForegroundColor DarkYellow
        } elseif ($View.IsDownload -and $Item['CacheHas'] -and -not $View.CanUpdatePackage) {
            Write-Host '  这个软件包已经是最新的，安装包位置里那份会直接复用，不会重复下载。' -ForegroundColor DarkYellow
        } else {
            Invoke-WinstListItemInstall -Context $Context -Row $Item['Row']
        }
        return $true
    }

    if ($Text -eq 'p') {
        if ($View.IsDownload) {
            Write-Host '  这是「仅下载软件包」类型的软件，请用 i) 下载软件包 / u) 更新软件包。' -ForegroundColor DarkYellow
        } else {
            # 只下载安装包（与「已下载包 → x 下载更新包」同一实现）：不安装、不写台账、不改系统项
            Invoke-WinstDownloadUpdates -Context $Context -Items @($Item) -Download
        }
        return $true
    }

    if ($Text -eq 'u') {
        if ($View.IsDownload) {
            if (-not $View.CanUpdatePackage) {
                Write-Host '  这个软件包现在没有可更新的版本。' -ForegroundColor DarkYellow
            } else {
                # 仅下载类型：更新 = 把已下载的软件包换成软件源里的新版（与「已下载包 → x」同一实现）
                Invoke-WinstDownloadUpdates -Context $Context -Items @($Item)
            }
        } elseif (-not $View.CanUpdate) {
            Write-Host '  这个软件现在没有可更新的版本。' -ForegroundColor DarkYellow
        } else {
            Invoke-WinstUpgradeAll -Context $Context -Items @($Item)
        }
        return $true
    }

    if ($Text -eq 'd') {
        if ($View.IsDownload) {
            Write-Host '  「仅下载软件包」类型的软件不安装到电脑，没有可卸载的东西；可以下载 / 更新 / 删除它的软件包。' -ForegroundColor DarkYellow
        } elseif (-not $Item['Installed']) {
            Write-Host '  这个软件没有安装，无法卸载。' -ForegroundColor DarkYellow
        } else {
            Write-WinstUninstallResult -Result (Invoke-WinstUninstallApp -Context $Context -Id $id)
        }
        return $true
    }

    if ($Text -eq 'x') {
        Remove-WinstSoftwareCachedPackage -Context $Context -Item $Item
        return $true
    }

    if ($Text -eq 's') {
        $null = Invoke-WinstSoftwareSourceRefresh -Context $Context -Id $id
        return $true
    }

    return $false
}
