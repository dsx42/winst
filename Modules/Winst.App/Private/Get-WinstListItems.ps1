#Requires -Version 5.1

function Get-WinstListItems {
    <#
    .SYNOPSIS
        读取清单文件并产出条目视图数组（含 Lookup，便于调用方复用同一份数据）。
    .OUTPUTS
        @{ Ok; Error; Warning; Exists; CommentLines; BadLines; Items; Lookup; Context }
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Context,
        [Parameter(Mandatory = $true)][string]$Path,
        [switch]$RefreshSources,
        [switch]$ListOnly,
        [switch]$BundleInstall,
        [switch]$RejectVersionConflict
    )

    $result = @{ Ok = $false; Error = ''; Warning = ''; Exists = $false
                 BadLines = @(); Items = @(); Lookup = $null; Refresh = $null }

    $read = Read-WinstList -Path $Path -RejectVersionConflict:$RejectVersionConflict
    if (-not $read.Ok) {
        $result.Error = $read.Error
        return $result
    }
    $result.Exists = $read.Exists
    $result.BadLines = @($read.BadLines)
    $result.CommentLines = @($read.CommentLines)

    $ids = @(foreach ($entry in $read.Entries) { [string]$entry['Id'] })
    if ($RefreshSources -and @($read.Entries).Count -gt 0) {
        $refresh = Update-WinstDisplaySources -Context $Context -Ids $ids -Quiet
        $result.Refresh = $refresh
        Write-WinstRefreshErrors -Errors $refresh.Errors
    }

    $scope = @{}
    if ($ListOnly) { $scope.Ids = $ids }
    $lookup = Get-WinstListLookups -Context $Context @scope
    if (-not $lookup.Ok) {
        $result.Error = $lookup.Error
        return $result
    }
    $options = Get-WinstState -Name WinstOptions
    if ($BundleInstall -and $options -and $options.Offline) {
        $Context = $Context.Clone()
        $Context['BundleDependencyIndex'] = Get-WinstDependencyIndex -Context $Context -BundleCacheIndex $lookup.CacheIndex
        $lookup.RowById = $Context['BundleDependencyIndex']['Rows']
    }
    $result.Context = $Context
    $result.Lookup = $lookup
    $result.Warning = [string]$lookup.Warning

    $result.Items = @(foreach ($entry in @($read.Entries)) {
        $id = [string]$entry['Id']
        (New-WinstListItem -Context $Context -Id $id -PinnedVersion ([string]$entry['Version']) -Lookup $lookup)
    })
    $result.Ok = $true
    return $result
}
