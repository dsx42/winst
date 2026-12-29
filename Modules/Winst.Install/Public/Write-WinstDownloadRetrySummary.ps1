#Requires -Version 5.1

function Write-WinstDownloadRetrySummary {
    $batch = Get-WinstState -Name WinstDownloadBatch
    if (-not $batch -or -not $batch.RetryIds.Count) { return }
    Write-Host '需要重新获取直链，请在交互终端重试原操作或执行以下命令：' -ForegroundColor Yellow
    foreach ($id in $batch.RetryIds.Keys) {
        Write-Host ('    winst download {0}' -f (Format-WinstCommandArgument -Value $id))
    }
}
