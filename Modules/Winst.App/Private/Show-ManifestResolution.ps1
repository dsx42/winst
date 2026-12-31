#Requires -Version 5.1

function Write-WinstResolveIssue {
    param($App, [string]$Reason, [string]$Color)

    Write-Host ('    - {0}（{1}）: {2}' -f (Get-EntryString -Entry $App -Key 'name'), `
        (Get-EntryString -Entry $App -Key 'id'), $Reason) -ForegroundColor $Color
}

function Write-WinstUnchangedVersions {
    param($Apps)

    $thresholdDays = 30
    $now = [datetime]::UtcNow
    $items = @(foreach ($app in $Apps) {
        $version = Get-WinstObservedSourceVersion -Plan $app
        if (-not $version) { continue }
        $firstSeen = Get-WinstVersionFirstSeenAt -Plan $app -Version $version
        if ($null -eq $firstSeen) { continue }
        $days = ($now - $firstSeen).Days
        if ($days -lt $thresholdDays) { continue }
        [pscustomobject]@{
            Id = Get-EntryString -Entry $app -Key 'id'
            Version = $version
            FirstSeen = $firstSeen
            Days = $days
        }
    })
    if ($items.Count -eq 0) { return }

    Write-Host ('  以下 {0} 个软件的版本至少 {1} 天未变化，建议核对上游版本和获取规则。' -f $items.Count, $thresholdDays) -ForegroundColor DarkYellow
    Write-Host '    未变化天数  首次获取日期  软件 id（当前版本）' -ForegroundColor Gray
    foreach ($item in ($items | Sort-Object -Property FirstSeen, Id)) {
        Write-Host ('    {0,7} 天  {1:yyyy-MM-dd}    {2}（{3}）' -f $item.Days, $item.FirstSeen.ToLocalTime(), $item.Id, $item.Version) -ForegroundColor Gray
    }
}

function Show-ManifestResolution {
    <#
    .SYNOPSIS
        渲染某软件源的软件清单：逐软件七个阶段 + 末尾汇总（有误项单列原因）。
    .DESCRIPTION
        面向普通用户：路径按本机设置展开为实际值，术语使用「软件清单」「安装包」等日常说法。
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Context,
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][object[]]$Apps,
        [switch]$Preview
    )

    Write-Section ('软件清单 · {0}' -f $Name)

    Write-Host ('  下面显示每个软件装到哪里、怎么用、以后怎么卸载。' ) -ForegroundColor DarkGray
    Write-Host ('  路径已按本机设置展开（软件安装到 {0}）；带 %XXX% 的内容表示会跟随该环境变量，切换变量即可整体切换版本。' -f $Context.InstallRoot) -ForegroundColor DarkGray

    $shortcutDirs = Get-WinstPlanShortcutDirectories

    $stateRead = Read-WinstState -InstallRoot $Context.InstallRoot
    $cacheIndex = (Read-WinstCacheIndex -PkgDir $Context.PkgDir).Index
    $succeeded = 0
    $failed = 0
    $retained = 0
    $index = 0
    foreach ($app in $Apps) {
        $index++
        if (Get-EntryBool -Entry $app -Key 'ok') {
            $succeeded++
            # 本次检测失败、沿用上次成功结果的条目：可用但版本不是本次读到的，单独计一档。
            if ((Get-EntryString -Entry $app -Key 'lastResolveError').Trim()) { $retained++ }
        } else {
            $failed++
        }
        Show-ResolvedAppPlan -Plan $app -Index $index -Total $Apps.Count -SourceName $Name `
            -InstallRoot $Context.InstallRoot -PkgDir $Context.PkgDir `
            @shortcutDirs -Context $Context -StateRead $stateRead -CacheIndex $cacheIndex
    }

    Write-Host ''
    Write-Host ('  ' + ('─' * 66)) -ForegroundColor DarkGray
    $summaryColor = 'Green'
    if ($failed -gt 0) { $summaryColor = 'Red' }
    elseif ($retained -gt 0) { $summaryColor = 'Yellow' }
    $summaryText = ('  汇总: 共 {0} 个软件，可用 {1} 个，有误 {2} 个' -f $Apps.Count, $succeeded, $failed)
    if ($retained -gt 0) {
        $summaryText += ('，另有 {0} 个本次检测失败（沿用上次成功结果）' -f $retained)
    }
    Write-Host $summaryText -ForegroundColor $summaryColor

    if ($failed -gt 0) {
        Write-Host '  以下软件没能读取到可用版本:' -ForegroundColor Red
        foreach ($app in $Apps) {
            if (Get-EntryBool -Entry $app -Key 'ok') { continue }
            Write-WinstResolveIssue -App $app -Reason (Get-EntryString -Entry $app -Key 'error') -Color Red
        }
    }
    if ($retained -gt 0) {
        Write-Host '  以下软件本次没能读到当前版本，展示的是上次成功的结果:' -ForegroundColor Yellow
        foreach ($app in $Apps) {
            $reason = (Get-EntryString -Entry $app -Key 'lastResolveError').Trim()
            if ($reason) { Write-WinstResolveIssue -App $app -Reason $reason -Color Yellow }
        }
    }

    Write-WinstUnchangedVersions -Apps $Apps

    $metaPath = Get-ManifestMetaPath -PkgDir $Context.PkgDir -Name $Name
    if ($Preview) {
        Write-Host ('  以上为预览结果，尚未保存（保存位置: {0}）' -f $metaPath) -ForegroundColor DarkGray
    } else {
        Write-Host ('  以上软件清单已保存到: {0}' -f $metaPath) -ForegroundColor DarkGray
    }
}
