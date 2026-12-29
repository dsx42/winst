#Requires -Version 5.1

function Wait-WinstDownloadRetry {
    # 一个文件的预检和传输共享 Attempts 与 Connect，代理切换不另计额度。
    param($Retry, [string]$Kind, [string]$Reason, [string]$Next, [switch]$Quiet)

    if ($Retry.Attempts -ge 3) { return $false }
    if ($Kind -eq 'Connect') {
        if ($Retry['Connect']) { return $false }
        $Retry['Connect'] = $true
    } elseif ($Kind -notin @('Http','Resolve','RefreshSource','Interrupted')) { return $false }
    $Retry.Attempts++
    $delay = 2 * $Retry.Attempts
    if (-not $Quiet) {
        Write-Host ('    {0}。{1} 秒后{2}（{3}/3）。' -f $Reason, $delay, $Next, $Retry.Attempts) -ForegroundColor DarkYellow
    }
    Start-Sleep -Seconds $delay
    return $true
}
