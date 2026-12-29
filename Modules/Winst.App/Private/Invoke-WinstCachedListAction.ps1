#Requires -Version 5.1

function Invoke-WinstCachedListAction {
    <#
    .SYNOPSIS
        执行「已下载包」里的一个动作（i / u / x / d / s）。
    .OUTPUTS
        [bool] 是否执行了动作（需要重新载入列表）
    #>
    param([hashtable]$Context, $View, [string]$Text)

    $Item = $View.Item

    if ($Text -eq 'i') {
        if ($View.IsDownload) {
            Write-Host '  这是「仅下载软件包」类型的软件，不安装到电脑；可用 x) 更新软件包、d) 删除软件包。' -ForegroundColor DarkYellow
        } elseif (-not $Item['InCatalog']) {
            Write-Host '  软件源里没有这个软件，无法安装；如需保留安装包请自行到上面的位置复制。' -ForegroundColor Yellow
        } else {
            Invoke-WinstListItemInstall -Context $Context -Row $Item['Row']
        }
        return $true
    }

    if ($Text -eq 'u') {
        if ($View.IsDownload) {
            Write-Host '  这是「仅下载软件包」类型的软件，没有安装记录；请用 x) 更新软件包。' -ForegroundColor DarkYellow
        } elseif (-not $View.CanUpdate) {
            Write-Host '  这个软件现在没有可更新的版本。' -ForegroundColor DarkYellow
        } else {
            Invoke-WinstUpgradeAll -Context $Context -Items @($Item)
        }
        return $true
    }

    if ($Text -eq 'x') {
        if ($View.Recovery -and $View.Recovery.Action) {
            $retry = Restore-WinstCachedDownload -Context $Context -Id ([string]$Item['Id'])
            if ($retry.Action -in @('Continue', 'Redownload')) {
                Invoke-WinstDownloadUpdates -Context $Context -Items @($Item) -Download -Retry
            } elseif ($retry.Message) {
                $color = 'Yellow'
                if ($retry.Changed -and -not $retry.Action) { $color = 'Green' }
                Write-Host ('  {0}' -f $retry.Message) -ForegroundColor $color
            }
        } elseif (-not $Item['HasPackageUpdate']) {
            if ($View.IsDownload) { Write-Host '  这个软件包已经是最新的，不需要重新下载。' -ForegroundColor DarkYellow }
            else { Write-Host '  这个安装包已经是最新的，不需要重新下载。' -ForegroundColor DarkYellow }
        } else {
            Invoke-WinstDownloadUpdates -Context $Context -Items @($Item)
        }
        return $true
    }

    if ($Text -eq 'd' -and $Item['CacheFileCount']) {
        # 与「软件列表 → x」共用同一套删除流程（展示内容 → 确认 → 删除）
        Remove-WinstSoftwareCachedPackage -Context $Context -Item $Item
        return $true
    }

    if ($Text -eq 's') {
        $null = Invoke-WinstSoftwareSourceRefresh -Context $Context -Id ([string]$Item['Id'])
        return $true
    }

    return $false
}
