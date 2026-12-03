#Requires -Version 5.1

function Test-WinstManifestSourceMayContainId {
    <#
    .SYNOPSIS
        用清单正文判断未解析 id 的归属；-KnownOnly 只接受清单中已知的条目。
    #>
    param([hashtable]$Context, $Source, [string]$Id, [hashtable]$Lookup, [switch]$KnownOnly)

    if (Get-EntryBool -Entry $Source -Key 'isLocal') {
        return (Test-WinstLocalManifestHasId -Context $Context -Id $Id -Lookup $Lookup)
    }
    if ($Lookup.ContainsKey('AllowUnknown')) { return ($Lookup.AllowUnknown -or $Lookup.Ids.Contains($Id)) }
    $Lookup.AllowUnknown = -not $KnownOnly
    $Lookup.Ids = New-WinstOrdinalDictionary
    $name = Get-EntryString -Entry $Source -Key 'name'
    $path = Get-ManifestCachePath -PkgDir $Context.PkgDir -Name $name
    if (-not $path) { return $Lookup.AllowUnknown }
    $read = Read-WinstJsonFileCached -Path $path
    if (-not $read.Ok -or $null -eq $read.Value) { return $Lookup.AllowUnknown }
    try { $entries = @(Get-ManifestEntries -Manifest $read.Value) }
    catch { return $Lookup.AllowUnknown }
    foreach ($entry in $entries) {
        $Lookup.Ids[(Get-EntryString -Entry $entry -Key 'id')] = $true
    }
    if ($KnownOnly) { return ($Lookup.Ids.Contains($Id)) }

    $meta = Read-ManifestMeta -PkgDir $Context.PkgDir -Name $name
    $ttl = [int](Get-ConfigValue -Config $Context.Config -Key 'manifestTTLHours' -Default 24)
    $stamp = [datetime]::MinValue
    if (-not $meta -or -not [datetime]::TryParse([string]$meta.FetchedAt, [ref]$stamp)) { return $true }
    $Lookup.AllowUnknown = ($ttl -le 0 -or ((Get-Date) - $stamp).TotalHours -ge $ttl)
    return ($Lookup.AllowUnknown -or $Lookup.Ids.Contains($Id))
}
