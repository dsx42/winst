#Requires -Version 5.1

function Compare-WinstVersion {
    <#
    .SYNOPSIS
        版本号语义化比较：返回 -1（A<B）/ 0（相等）/ 1（A>B）。
    .DESCRIPTION
        去除首尾空白和单个 `v` 或 `V` 前缀，忽略 `+` 后的构建元数据，分离首个 `-` 后的预发布标识。
        核心按数字串和字母串切分。从左到右将相邻的四位年份和英文月份缩写（Jan 至 Dec，忽略大小写）
        配对，每段只参与一次。不论原顺序，均按年、月两个数字段比较，如 `Nov2026` = `2026.11`。
        数字段按数值比较，其余按字符串比较（忽略大小写）。缺段按 0 补齐（`1.0` = `1.0.0`）。
        预发布版低于同核心正式版。预发布标识按点分段，数字按数值比较且低于文字，
        文字区分大小写，前缀相同则较短者低。
        切分让 `8u504` 与 `8u512`、`8u1504` 与 `8u504` 这类「数字 + 字母混合」写法也能按数值比较。
    #>
    param([string]$A, [string]$B)

    $sa = Get-NormalizedVersionString -Value $A
    $sb = Get-NormalizedVersionString -Value $B

    # 严格和宽松写法共用同一套规则，避免相同核心段因另一侧写法而改变比较关系。
    $idx = $sa.IndexOf('+')
    if ($idx -ge 0) { $sa = $sa.Substring(0, $idx) }
    $idx = $sb.IndexOf('+')
    if ($idx -ge 0) { $sb = $sb.Substring(0, $idx) }

    $preA = ''
    $preB = ''
    $idx = $sa.IndexOf('-')
    if ($idx -ge 0) { $preA = $sa.Substring($idx + 1); $sa = $sa.Substring(0, $idx) }
    $idx = $sb.IndexOf('-')
    if ($idx -ge 0) { $preB = $sb.Substring($idx + 1); $sb = $sb.Substring(0, $idx) }

    $partsA = @(Get-WinstVersionTokens -Value $sa)
    $partsB = @(Get-WinstVersionTokens -Value $sb)
    $count = $partsA.Count
    if ($partsB.Count -gt $count) { $count = $partsB.Count }

    for ($i = 0; $i -lt $count; $i++) {
        $pa = '0'
        $pb = '0'
        if ($i -lt $partsA.Count) { $pa = [string]$partsA[$i] }
        if ($i -lt $partsB.Count) { $pb = [string]$partsB[$i] }

        $cmp = Compare-WinstVersionTokens -A $pa -B $pb
        if ($cmp -ne 0) { return $cmp }
    }

    $hasPreA = ($preA.Length -gt 0)
    $hasPreB = ($preB.Length -gt 0)
    if ($hasPreA -and -not $hasPreB) { return -1 }
    if (-not $hasPreA -and $hasPreB) { return 1 }
    if ($hasPreA -and $hasPreB) {
        return (Compare-WinstSemVer -PreA $preA.Split('.') -PreB $preB.Split('.'))
    }
    return 0
}
