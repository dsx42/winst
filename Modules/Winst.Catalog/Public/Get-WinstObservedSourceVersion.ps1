#Requires -Version 5.1

function Get-WinstObservedSourceVersion {
    <#
    .SYNOPSIS
        读取本次成功解析的源版本。详情页可包含沿用的版本，包内取版和缓存版本均不计入。
    #>
    param($Plan, [switch]$IncludeRetained)

    if (-not (Get-EntryBool -Entry $Plan -Key 'ok') -or
        (Get-EntryBool -Entry $Plan -Key 'versionFromPackage') -or
        (Get-EntryBool -Entry $Plan -Key 'versionFromCache') -or
        (-not $IncludeRetained -and (Get-EntryString -Entry $Plan -Key 'lastResolveError'))) { return '' }

    $version = (Get-EntryString -Entry $Plan -Key 'version').Trim()
    if ($version -ieq 'unknown') { return '' }
    return $version
}
