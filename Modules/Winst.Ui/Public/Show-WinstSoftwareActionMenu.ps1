#Requires -Version 5.1

function Show-WinstSoftwareActionMenu {
    <#
    .SYNOPSIS
        按软件状态渲染可选动作（i / p / u / d / x / s），仅展示当前可用的项。
    #>
    param($View)

    $Item = $View.Item

    Write-Host ''
    if ($View.IsDownload) {
        # 仅下载类型的软件提供下载、更新与删除软件包的操作
        if (-not $Item['CacheHas']) {
            Write-Host '  i) 下载软件包（只下载到安装包位置，不安装到电脑）' -ForegroundColor White
        }
        if ($View.CanUpdatePackage) {
            Write-Host ('  u) 更新软件包（{0}  →  {1}）' -f [string]$Item['CacheVersionText'], $View.PackageTarget) -ForegroundColor White
        }
        if ($Item['CacheHas']) {
            Write-Host ('  x) 删除已下载的软件包（{0} 个文件）' -f [int]$Item['CacheFileCount']) -ForegroundColor White
        }
    } else {
        if (-not $Item['Installed']) {
            Write-Host '  i) 安装（缓存里有这个包就直接用，不再重复下载）' -ForegroundColor White
        }
        Write-Host '  p) 下载软件包（只下载到安装包位置，不安装到电脑）' -ForegroundColor White
        if ($View.CanUpdate -and -not $Item['LatestVersion']) {
            Write-Host ('  u) 更新（{0}）' -f $Item['InstalledUpdateHint']) -ForegroundColor White
        } elseif ($View.CanUpdate) {
            Write-Host ('  u) 更新到 {0}（现在是 {1}）' -f [string]$Item['LatestVersion'], [string]$Item['InstalledVersionText']) -ForegroundColor White
        }
        if ($Item['Installed']) {
            Write-Host '  d) 卸载（从电脑上移除这个软件）' -ForegroundColor White
        }
        if ($Item['CacheHas']) {
            Write-Host ('  x) 删除已下载的安装包（{0} 个文件）' -f [int]$Item['CacheFileCount']) -ForegroundColor White
        }
    }
    Write-Host '  s) 刷新这个软件条目的软件源' -ForegroundColor White
    Write-Host '  b) 返回列表    q) 退出' -ForegroundColor DarkGray
}
