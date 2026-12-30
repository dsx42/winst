#Requires -Version 5.1

function Complete-WinstUpdateEntry {
    # 将批次中的安装结果映射回原更新条目。
    param($EntryResult)

    $one = $EntryResult.Target.Result
    $EntryResult.Target = $null
    if ($one.Cancelled) {
        $EntryResult.Action = 'cancelled'
    } elseif (-not $one.Ok) {
        $EntryResult.Network = [bool]$one.Network
        $EntryResult.Action = 'failed'
    } elseif ($one.Skipped) {
        $EntryResult.Action = 'skipped'
    } else {
        $EntryResult.Action = 'updated'
    }
}
