#Requires -Version 5.1

function Format-WinstTransferTime {
    param([double]$Seconds)

    $minutes = [Math]::Floor($Seconds / 60)
    $clock = '{0:00}:{1:00}' -f ($minutes % 60), ([Math]::Floor($Seconds) % 60)
    if ($minutes -lt 60) { return $clock }
    return ('{0:00}:{1}' -f [Math]::Floor($minutes / 60), $clock)
}

function Format-WinstTransferSize {
    param([double]$Bytes, [double]$Total)

    $units = @('B','KiB','MiB','GiB','TiB')
    $index = 0
    $scale = 1.0
    while ([Math]::Max($Bytes, $Total) -ge $scale * 1024 -and $index -lt $units.Count - 1) {
        $scale *= 1024
        $index++
    }
    if ($Total -gt 0) {
        return ('{0:F2} / {1:F2} {2}' -f ($Bytes / $scale), ($Total / $scale), $units[$index])
    }
    return ('{0:F1} {1}' -f ($Bytes / $scale), $units[$index])
}

function Format-WinstDownloadProgress {
    param($DownloadedBytes, $TotalBytes, $Status, [double]$Elapsed, [double]$Rate, [int]$Width)

    $used = '已用 ' + (Format-WinstTransferTime $Elapsed)
    $speed = ''
    if ($Rate -gt 0) { $speed = '  ' + (Format-WinstTransferSize $Rate) + '/s' }

    if ($Status -eq 'Metadata') {
        $lines = @(('正在获取磁力链接元数据……  ' + $used), $used)
    } elseif ($null -eq $DownloadedBytes) {
        $lines = @(('下载中……  ' + $used), $used)
    } elseif ($TotalBytes -gt 0 -and $DownloadedBytes -le $TotalBytes) {
        $ratio = $DownloadedBytes / [double]$TotalBytes
        $filled = [Math]::Floor(20 * $ratio)
        $bar = '[' + ('#' * $filled) + ('-' * (20 - $filled)) + '] '
        $percent = '{0:F1}%' -f ([Math]::Floor(1000 * $ratio) / 10)
        $amount = $percent + '  ' + (Format-WinstTransferSize $DownloadedBytes $TotalBytes)
        $eta = ''
        if ($Rate -gt 0 -and $DownloadedBytes -lt $TotalBytes) {
            $eta = '  剩余 ' + (Format-WinstTransferTime ([Math]::Ceiling(($TotalBytes - $DownloadedBytes) / $Rate)))
        }
        $lines = @(($bar + $amount + $speed + $eta), ($bar + $amount + $speed), ($bar + $amount), $amount, $percent)
    } else {
        $amount = '已下载 ' + (Format-WinstTransferSize $DownloadedBytes)
        $lines = @(($amount + $speed + '  ' + $used), ($amount + '  ' + $used), $amount, $used)
    }

    foreach ($line in $lines) {
        $columns = Get-DisplayWidth $line
        if ($columns -le $Width) { return @{ Text = $line; Width = $columns } }
    }
    return @{ Text = ''; Width = 0 }
}
