#Requires -Version 5.1

function Get-EntryBool {
    <#
    .SYNOPSIS
        读取布尔字段，兼容 JSON 布尔与字符串写法（true/false、1/0、yes/no、on/off）。
    #>
    param(
        $Entry,
        [Parameter(Mandatory = $true)]
        [string]$Key,
        [bool]$Default
    )

    $value = Get-EntryValue -Entry $Entry -Key $Key
    if ($null -eq $value) { return $Default }
    if ($value -is [bool]) { return $value }
    $text = ([string]$value).Trim()
    if (-not $text) { return $Default }
    if ($text -in @('true', '1', 'yes', 'on')) { return $true }
    if ($text -in @('false', '0', 'no', 'off')) { return $false }
    return $Default
}
