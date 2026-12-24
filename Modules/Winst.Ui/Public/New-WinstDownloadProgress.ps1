#Requires -Version 5.1

function New-WinstDownloadProgress {
    <#
    .SYNOPSIS
        为本次传输创建单行进度回调；首次上报时计时，传入 End 结束当前行。
    #>
    param([switch]$Quiet)

    if ($Quiet) { return }
    try {
        if ($Host.Name -ne 'ConsoleHost' -or [Console]::IsOutputRedirected -or [Console]::WindowWidth -le 1) { return }
    } catch { return }

    # 闭包在新的模块作用域内执行，保留原模块中格式化函数的引用。
    $format = ${function:Format-WinstDownloadProgress}
    $sample = @{ Clock = (New-Object Diagnostics.Stopwatch); Millis = -500; Bytes = $null; Rate = 0; Width = 0; Disabled = $false }
    return {
        param($DownloadedBytes, $TotalBytes, $Status)

        try {
            if ($Status -eq 'End') {
                # 最后一帧可能早于传输结束，清除它，让引擎结果占用这一行。
                if ($sample.Width) {
                    $columns = [Math]::Min($sample.Width, [Console]::WindowWidth - 1)
                    [Console]::Write("`r" + (' ' * [Math]::Max(0, $columns)) + "`r")
                    $sample.Width = 0
                }
                return
            }
            if ($sample.Disabled) { return }
            if (-not $sample.Clock.IsRunning) { $sample.Clock.Start() }
            $now = $sample.Clock.ElapsedMilliseconds
            $interval = $now - $sample.Millis
            if ($interval -lt 500) { return }

            if ($null -ne $DownloadedBytes) { $DownloadedBytes = [long]$DownloadedBytes }
            if ($DownloadedBytes -lt 0 -or $Status -eq 'Metadata') { $DownloadedBytes = $null }
            # 从本次起点计算增量，平滑最近的速度；停滞、回退或缺少计数时重新采样。
            if ($null -ne $sample.Bytes -and $null -ne $DownloadedBytes -and $DownloadedBytes -gt $sample.Bytes) {
                $rate = ($DownloadedBytes - $sample.Bytes) * 1000.0 / $interval
                if ($sample.Rate -gt 0) { $rate = (2 * $sample.Rate + $rate) / 3 }
                $sample.Rate = $rate
            } else { $sample.Rate = 0 }
            $sample.Millis = $now
            $sample.Bytes = $DownloadedBytes

            $room = [Console]::WindowWidth - 1
            if ($room -le 0) { return }
            $line = & $format $DownloadedBytes ([long]$TotalBytes) $Status ($now / 1000.0) $sample.Rate $room
            $padding = [Math]::Max(0, [Math]::Min($sample.Width, $room) - $line.Width)
            [Console]::Write("`r" + $line.Text + (' ' * $padding))
            $sample.Width = $line.Width + $padding
        } catch {
            # 终端不可用时，下载和校验仍按引擎给出的结果继续。
            $sample.Disabled = $true
        }
    }.GetNewClosure()
}
