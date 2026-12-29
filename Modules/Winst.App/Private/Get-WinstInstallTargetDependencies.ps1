#Requires -Version 5.1

function Get-WinstDependencyAction {
    param($Entry, $Ledger)

    $installed = Get-EntryString $Ledger 'version'
    if (-not $installed) { return '未安装' }
    # 包内取版或缓存版本不能独立证明已有更新。
    $version = [string]$Entry['Version']
    if ($version -and -not (Get-EntryBool $Entry['Plan'] 'versionFromPackage') -and
        -not (Get-EntryBool $Entry['Plan'] 'versionFromCache') -and
        (Compare-WinstVersion -A $version -B $installed) -gt 0) {
        return ('可更新到 {0}' -f $version)
    }
}

function Get-WinstInstallTargetDependencies {
    <#
    .SYNOPSIS
        按本体选定的来源展开依赖，保留每个安装或更新步骤所选的来源条目。
    .OUTPUTS
        @{ Ok; Steps = @( @{ Name; Entry; ActionText } ); Network; Error }
    #>
    param([hashtable]$Context, $Plan, $State)

    $result = @{ Ok = $true; Steps = @(); Network = $false; Error = '' }
    $planId = Get-EntryString $Plan 'id'
    if ((Get-EntryString $Plan 'type') -eq 'download' -or -not @(Get-EntryArray $Plan 'dependencies').Count) { return $result }

    # 新目标或刷新后的来源可能引入尚未解析的依赖。每个 id 本轮只检查一次。
    $checked = New-WinstOrdinalDictionary
    $networkIds = New-WinstOrdinalDictionary
    while ($true) {
        $resolved = Resolve-WinstDependencyOrder -Context $Context -Id $planId -Plan $Plan
        if (-not $resolved.Ok) {
            $result.Ok = $false
            $result.Error = $resolved.Error
            return $result
        }
        $dependencies = @($resolved.Missing) + @($resolved.Order)
        $ids = @(foreach ($dep in $dependencies) {
            $id = [string]$dep['Id']
            if (-not $checked.Contains($id)) { $checked[$id] = $true; $id }
        })
        if (-not $ids.Count) { break }
        $refresh = Update-WinstDisplaySources -Context $Context -Ids $ids -Quiet
        Write-WinstRefreshErrors -Errors $refresh.Errors
        foreach ($id in $refresh.NetworkIds) { $networkIds[$id] = $true }
        if ($refresh.Skipped -or -not $refresh.Refreshed) { break }
    }

    $rows = (Get-WinstDependencyIndex -Context $Context)['Rows']
    foreach ($dep in $dependencies) {
        $id = [string]$dep['Id']
        $ledger = Get-WinstInstalledApp -State $State -Id $id
        $entry = $null
        if ($rows.Contains($id)) { $entry = Get-WinstRowBestPlanEntry -Row $rows[$id] }
        if (-not $entry -or -not $entry['Plan']) {
            if ($ledger) { continue }
            $result.Ok = $false
            $result.Network = $networkIds.Contains($id)
            $result.Error = ('依赖「{0}」未安装且没有可用的安装计划，已跳过「{1}」。' -f $id, $planId)
            return $result
        }

        $action = Get-WinstDependencyAction -Entry $entry -Ledger $ledger
        if (-not $action) { continue }
        $name = [string]$rows[$id]['Name']
        if (-not $name) { $name = $id }
        $result.Steps += @{ Name = $name; Entry = $entry; ActionText = $action }
    }
    return $result
}
