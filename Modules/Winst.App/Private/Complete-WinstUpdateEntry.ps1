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
        # 失败原因就地打印过就不再重复；没有的话在这里补一句，否则汇总只剩「失败 1」
        if (-not [bool]$one.FailureShown) {
            $reason = Get-WinstInstallFailureReason -Result $one
            Write-Host ''
            Write-Host ('  {0}: 更新失败 —— {1}' -f $EntryResult.Name, $reason) -ForegroundColor Red
        }
    } elseif ($one.Skipped) {
        $EntryResult.Action = 'skipped'
    } else {
        $EntryResult.Action = 'updated'
    }
}
