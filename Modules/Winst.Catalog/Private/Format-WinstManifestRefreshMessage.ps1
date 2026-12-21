#Requires -Version 5.1

function Format-WinstManifestRefreshMessage {
    <#
    .SYNOPSIS
        刷新结果消息（本地 / 已是最新 / 刷新成功三种前缀；按需解析时附「按需解析 x / y」）。
    .DESCRIPTION
        本次检测失败但沿用上次成功结果的条目单独列一档：它们的 ok 仍为真，并入「可用」会让
        刷新结果看起来毫无问题，而实际有软件没读到当前版本。
    .OUTPUTS
        [string]
    #>
    param([switch]$IsLocal, [switch]$ReusedFromCache, [string]$Version, [int]$EntryCount,
        [int]$Succeeded, [int]$Failed, [int]$ResolvedCount, [switch]$OnDemand, [int]$Retained = 0)

    $prefix = '刷新成功'
    if ($ReusedFromCache) { $prefix = '清单已是最新' }
    if ($IsLocal) { $prefix = '已读取本地清单' }

    $retainText = ''
    if ($Retained -gt 0) {
        $retainText = ('；另有 {0} 个本次检测失败，已保留上次成功结果（不算在可用里）' -f $Retained)
    }

    if ($OnDemand) {
        return ('{0}，版本 {1}；按需解析 {2} / {3} 个软件，可用 {4} / 有误 {5}{6}' -f `
            $prefix, (Format-ManifestVersion -Version $Version), $ResolvedCount, $EntryCount, $Succeeded, $Failed, $retainText)
    }
    return ('{0}，版本 {1}；共 {2} 个软件，可用 {3} / 有误 {4}{5}' -f `
        $prefix, (Format-ManifestVersion -Version $Version), $EntryCount, $Succeeded, $Failed, $retainText)
}
