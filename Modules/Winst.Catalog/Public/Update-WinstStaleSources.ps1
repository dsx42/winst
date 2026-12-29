#Requires -Version 5.1

function Update-WinstStaleSources {
    <#
    .SYNOPSIS
        默认按清单和逐条版本信息的有效期刷新软件源。
    .DESCRIPTION
        -OnlyIds 限定逐条解析的范围，空集合跳过刷新。未限定时，清单超过有效期且没有待刷条目才全量解析。
        -Force 立即重新读取清单并解析指定范围。
        -InstalledApps 用于手动刷新已装软件：从安装记录、解析锁及清单正文识别来源，只解析对应的已装软件。
        离线和预览模式直接使用已有缓存。
    .OUTPUTS
        @{ Refreshed; Failed; Skipped; Errors; Network; NetworkIds }
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Context,
        [switch]$Quiet,
        [switch]$Force,
        [string[]]$OnlyIds = @(),
        [System.Collections.IDictionary]$InstalledApps
    )

    $result = @{ Refreshed = 0; Failed = 0; Skipped = $false; Errors = @(); Network = $false; NetworkIds = @() }
    $options = Get-WinstState -Name WinstOptions
    if ($options -and ($options.Offline -or $options.DryRun)) { $result.Skipped = $true; return $result }

    $installedOnly = $PSBoundParameters.ContainsKey('InstalledApps')
    $hasOnlyIds = $installedOnly -or $PSBoundParameters.ContainsKey('OnlyIds')
    if ($installedOnly) { $OnlyIds = @($InstalledApps.Keys) }
    if ($hasOnlyIds -and $OnlyIds.Count -eq 0) { $result.Skipped = $true; return $result }

    $persistUnavailable = Get-WinstState -Name WinstManifestPersistUnavailable
    try { $ttl = [int](Get-ConfigValue -Config $Context.Config -Key 'manifestTTLHours') } catch { $ttl = 24 }
    $now = Get-Date
    $staleSources = @()
    foreach ($source in @(Get-ManifestSourceList -Context $Context)) {
        $name = [string]$source['name']
        try {
            $meta = Read-ManifestMeta -PkgDir $Context.PkgDir -Name $name
            $ids = $OnlyIds
            if (-not $Force -or $installedOnly) {
                $resolvedAtById = New-WinstOrdinalDictionary
                if ($meta -and $meta.HasApps) {
                    foreach ($app in @($meta.Apps)) {
                        $id = Get-EntryString -Entry $app -Key 'id'
                        if ($id -and -not $resolvedAtById.Contains($id)) {
                            $resolvedAtById[$id] = Get-EntryString -Entry $app -Key 'resolvedAt'
                        }
                    }
                }
                $candidates = $OnlyIds
                if (-not $hasOnlyIds) { $candidates = $resolvedAtById.Keys }
                $lookup = @{}
                $ids = @(foreach ($id in $candidates) {
                    if ($resolvedAtById.Contains($id)) {
                        if ($Force -or (Test-WinstResolvedAtStale -ResolvedAt $resolvedAtById[$id] -Now $now -TtlHours $ttl)) { $id }
                    } elseif ($installedOnly -and (Get-EntryString -Entry $InstalledApps[$id] -Key 'manifestOrigin') -ieq $name) {
                        $id
                    } elseif (Test-WinstManifestSourceMayContainId -Context $Context -Source $source -Id $id -Lookup $lookup -KnownOnly:$installedOnly) {
                        $id
                    }
                })
            }

            if ($installedOnly -and $ids.Count -eq 0) { continue }
            if ($persistUnavailable.ContainsKey((Get-ManifestMetaPath -PkgDir $Context.PkgDir -Name $name))) {
                $result.Failed++
                $result.Errors += ('{0}: 上次刷新已取到最新数据，但缓存写不进去（目标盘当前不可用，或缓存目录不允许写入）；本会话内不再重复刷新。' -f $name)
                continue
            }
            if (-not $Force -and $ids.Count -eq 0) {
                if ($hasOnlyIds) { continue }
                # 候选均有效时，仅源本体过期才全量刷新以发现新增软件。
                $stamp = [datetime]::MinValue
                if ($ttl -gt 0 -and $meta -and [datetime]::TryParse([string]$meta.FetchedAt, [ref]$stamp) -and
                    ($now - $stamp).TotalHours -lt $ttl) { continue }
            }
            $staleSources += @{ Source = $source; Ids = $ids }
        } catch {
            $result.Failed++
            $result.Errors += ('{0}: {1}' -f $name, $_.Exception.Message)
        }
    }
    if ($staleSources.Count -eq 0) { return $result }

    if (-not $Quiet) {
        if ($Force) {
            Write-Host '  正在刷新软件源 …' -ForegroundColor Gray
        } else {
            Write-Host ('  正在更新软件源（版本信息超过 {0} 小时的按需刷新）…' -f $ttl) -ForegroundColor Gray
        }
    }
    foreach ($pending in $staleSources) {
        $source = $pending.Source
        $name = [string]$source['name']
        $ids = $pending.Ids
        if (-not $Quiet) { Write-Host ('    刷新软件源 {0} …' -f $name) -ForegroundColor Gray }
        $r = Update-ManifestSource -Context $Context -Source $source -Force:$Force -OnlyIds $ids -IncludeUnresolved:(-not $hasOnlyIds -and $ids.Count -gt 0)
        if ($r.Network) {
            $result.Network = $true
            $result.NetworkIds += $ids
        }
        if ($r.Success) {
            $result.Refreshed++
        } else {
            $result.Failed++
            $result.Errors += ('{0}: {1}' -f $name, $r.Message)
        }
    }
    return $result
}
