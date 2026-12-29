#Requires -Version 5.1

function Get-WinstToolUpdate {
    <#
    .SYNOPSIS
        对照台账与软件源判断引擎或 winst 是否需要更新。任一侧版本未知时保留现有安装。
    #>
    param([hashtable]$Context, [string]$Id)

    $entry = Get-WinstInstalledApp -State (Read-WinstState -InstallRoot $Context.InstallRoot).State -Id $Id
    $installedVersion = Get-EntryString -Entry $entry -Key 'version'
    if (-not $installedVersion -or $installedVersion -ieq 'unknown') { return }

    if ($Id -ceq 'winst') {
        $resolved = Get-WinstManifestAppPlan -Context $Context -Id $Id -PreferSource (Get-WinstOfficialManifestName)
    } else {
        $resolved = Get-WinstManifestAppPlan -Context $Context -Id $Id -RequiredSource (Get-WinstOfficialManifestName)
    }
    if (-not $resolved.Ok) { return }
    $latest = Get-EntryString -Entry $resolved.Plan -Key 'version'
    if (-not $latest -or $latest -ieq 'unknown') { return }
    if ((Compare-WinstVersion -A $latest -B $installedVersion) -le 0) { return }

    return @{ InstalledVersion = $installedVersion; Latest = $latest; Resolved = $resolved }
}
