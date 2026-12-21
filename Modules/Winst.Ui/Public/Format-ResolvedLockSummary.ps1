#Requires -Version 5.1

function Format-ResolvedLockSummary {
    <#
    .SYNOPSIS
        把软件清单概况格式化为一行文本（软件数 / 可用 / 有误 / 读取时间）。
    .DESCRIPTION
        「上次检测失败、已沿用旧结果」的条目按 lastResolveError 单独计一档：
        它们的 ok 仍为真（沿用上次成功结果，仍可安装），并入「可用」会让刷新结果看起来毫无问题。
    #>
    param($Meta)

    if (-not $Meta -or -not $Meta.HasApps) { return '还没读取过（请先刷新软件源）' }

    $apps = @($Meta.Apps)
    $okCount = 0
    $retainedCount = 0
    foreach ($app in $apps) {
        if (-not (Get-EntryBool -Entry $app -Key 'ok')) { continue }
        $okCount++
        if ((Get-EntryString -Entry $app -Key 'lastResolveError').Trim()) { $retainedCount++ }
    }

    $text = ('{0} 个软件（可用 {1} / 有误 {2}）' -f $apps.Count, $okCount, ($apps.Count - $okCount))
    if ($retainedCount -gt 0) {
        $text += ('；其中 {0} 个上次检测失败、沿用旧结果' -f $retainedCount)
    }
    if ($Meta.ResolvedAt) { $text += '  读取于 ' + (Format-ManifestTime -Value $Meta.ResolvedAt) }
    return $text
}
