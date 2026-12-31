#Requires -Version 5.1

function Get-WinstVersionFirstSeenAt {
    <#
    .SYNOPSIS
        返回当前版本首次获取的 UTC 时间。比较改写后的完整版本文本，构建号也参与比较。
    #>
    param($Plan, [string]$Version)

    $observation = Get-EntryValue -Entry $Plan -Key 'versionObservation'
    if (-not $Version -or (Get-EntryString -Entry $observation -Key 'version') -cne $Version) { return $null }

    $value = Get-EntryValue -Entry $observation -Key 'firstSeenAt'
    if ($value -is [datetime]) { return $value.ToUniversalTime() }
    $stamp = [datetime]::MinValue
    if ([datetime]::TryParse([string]$value, [cultureinfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$stamp)) {
        return $stamp.ToUniversalTime()
    }
    return $null
}
