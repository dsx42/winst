#Requires -Version 5.1

function Get-WinstTransitFileName {
    <#
    .SYNOPSIS
        从中转页的路径或单个无键名查询串识别源文件名。不能按文件规则唯一定位时跳过该候选。
    #>
    param([string]$Url, $FileRule)

    $uri = $null
    if (-not [Uri]::TryCreate($Url, [UriKind]::Absolute, [ref]$uri)) { return '' }
    $names = @(Get-FileNameFromUrl -Url $uri.AbsolutePath)
    if ($uri.Query.Length -gt 1 -and $uri.Query -notmatch '[&=;]') {
        $names += [Uri]::UnescapeDataString($uri.Query.Substring(1))
    }

    $selected = ''
    foreach ($name in $names) {
        if (-not (Test-WinstSafePathSegment -Name $name)) { continue }
        # 查询串存在时，未声明文件规则就不能把裸路径的动作名当成文件名。
        if ($uri.Query -and -not [IO.Path]::HasExtension($name) -and -not $FileRule) { continue }
        if ($FileRule -and -not (Test-CompiledMatchRule -Rule $FileRule -Text $name)) { continue }
        if ($selected -and $selected -cne $name) { return '' }
        $selected = $name
    }
    return $selected
}
