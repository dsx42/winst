#Requires -Version 5.1

function Test-WinstPastePlan {
    param($Plan)

    $files = @(Get-EntryArray -Entry (Get-EntryValue $Plan 'download') -Key 'files')
    return $files.Count -gt 0 -and (Get-EntryBool $files[0] 'thenPasteUrl')
}

function Get-WinstLocalToolEntries {
    # 优先复用内存中的清单。只加载过部分条目时，直接筛选本地解析锁，不为查引擎重建清单视图。
    param($Context, [string[]]$Ids)

    $rows = Get-WinstState -Name WinstSearchCatalogCache
    if ($null -ne $rows) {
        foreach ($row in $rows) {
            if ($row.Id -cin $Ids) { $row.Sources }
        }
        return
    }

    foreach ($source in @(Get-ManifestSourceList -Context $Context)) {
        $name = [string]$source['name']
        foreach ($app in @(Get-ManifestResolvedApps -PkgDir $Context.PkgDir -Name $name)) {
            if ($app -is [System.Collections.IDictionary]) { $id = $app['id'] }
            elseif ($app -and $app.PSObject.Properties['id']) { $id = $app.id }
            else { continue }
            if ($id -cin $Ids) { @{ Source = $name; Plan = $app; Ok = Get-EntryBool $app 'ok' } }
        }
    }
}

function Get-WinstPasteTargets {
    # 只看选定的计划及本地引导工具定义。普通包的缓存、任务和摘要留到实际取包时检查。
    param($Context, $Targets, $Batch)

    $pasteIds = $Batch.PasteIds
    foreach ($target in $Targets) {
        $plan = $target.Parameters.Plan
        if (Test-WinstPastePlan $plan) { $pasteIds[$plan.id] = $true }
        foreach ($step in $target.Dependencies) {
            $plan = $step.Entry.Plan
            if (Test-WinstPastePlan $plan) { $pasteIds[$plan.id] = $true }
        }
    }

    $downloadId = Get-WinstDownloadEngineId
    $extractId = Get-WinstExtractEngineId
    $toolIds = @($downloadId, $extractId, 'winst')
    $official = Get-WinstOfficialManifestName
    foreach ($entry in Get-WinstLocalToolEntries -Context $Context -Ids $toolIds) {
        if (-not $entry.Ok) { continue }
        $id = $entry.Plan.id
        if ($id -cne 'winst' -and $entry.Source -cne $official) { continue }
        if (Test-WinstPastePlan $entry.Plan) { $pasteIds[$id] = $true }
    }
    if (-not $pasteIds.Count) { return }

    # 同一 id 的其他来源也参与冲突判定。只准备相关步骤，执行时仍使用完整依赖列表。
    $downloadTool = $pasteIds.Contains($downloadId)
    $extractTool = $pasteIds.Contains($extractId)
    foreach ($target in $Targets) {
        $plan = $target.Parameters.Plan
        $install = -not $target.Parameters.DownloadOnly
        $engine = $downloadTool -or ($install -and $extractTool)
        $main = $engine -or $pasteIds.Contains($plan.id) -or ($extractTool -and (Get-EntryValue $plan 'packageVersion'))
        $steps = @(foreach ($step in $target.Dependencies) {
            $dep = $step.Entry.Plan
            if ($engine -or $pasteIds.Contains($dep.id) -or ($extractTool -and (Get-EntryValue $dep 'packageVersion'))) { $step }
        })
        if ($main -or $steps.Count -or ($install -and $pasteIds.Contains('winst'))) {
            $target['PrepareMain'] = $main
            $target['PrepareDependencies'] = $steps
            $target
        }
    }
}
