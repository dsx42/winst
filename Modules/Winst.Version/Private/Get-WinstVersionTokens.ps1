#Requires -Version 5.1

function Get-WinstVersionTokens {
    <#
    .SYNOPSIS
        将核心版本切成数字串和字母串，遇到相邻的年份和英文月份缩写时按年、月输出两个数字串。
    #>
    param([string]$Value)

    $found = Select-String -InputObject ([string]$Value) -Pattern '\p{Nd}+|\p{L}+' -AllMatches -CaseSensitive
    if (-not $found) { return }

    $parts = $found.Matches
    $yearPattern = '^[0-9]{4}$'
    $months = @{
        Jan = '1'; Feb = '2'; Mar = '3'; Apr = '4';  May = '5';  Jun = '6'
        Jul = '7'; Aug = '8'; Sep = '9'; Oct = '10'; Nov = '11'; Dec = '12'
    }

    # 从左到右配对，已匹配的两段不再与后续分段组合。
    for ($i = 0; $i -lt $parts.Count; $i++) {
        $part = $parts[$i].Value
        if ($i + 1 -eq $parts.Count) { $part; break }

        $next = $parts[$i + 1].Value
        if ($months.ContainsKey($next) -and $part -match $yearPattern) {
            $part
            $months[$next]
            $i++
        } elseif ($months.ContainsKey($part) -and $next -match $yearPattern) {
            $next
            $months[$part]
            $i++
        } else {
            $part
        }
    }
}
