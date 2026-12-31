#Requires -Version 5.1

function Merge-WinstManifestApps {
    <#
    .SYNOPSIS
        用同一份解析锁合并当前版本首次获取时间、失败沿用结果和按需刷新未命中的条目。
    .OUTPUTS
        @{ Apps; Retained; Resolved }
    #>
    param($Apps, $Entries, $Meta, $OnlySet, $Session)

    $previous = New-WinstOrdinalDictionary
    if ($Meta -and $Meta.HasApps) {
        foreach ($oldApp in $Meta.Apps) {
            $oldId = Get-EntryString -Entry $oldApp -Key 'id'
            if ($oldId -and -not $previous.Contains($oldId)) { $previous[$oldId] = $oldApp }
        }
    }

    # 上次写盘失败时，保留本次涉及的条目在会话里更新的解析结果。
    # 逐条比较 UTC 尝试时间，未命中的条目和其它进程刚写的新结果以锁内记录为准。
    if ($Session) {
        foreach ($pending in $Session.Apps) {
            $id = Get-EntryString -Entry $pending -Key 'id'
            if (-not $id -or ($OnlySet -and -not $OnlySet.Contains($id))) { continue }
            if ((Get-EntryString -Entry $pending -Key 'resolvedAt') -gt (Get-EntryString -Entry $previous[$id] -Key 'resolvedAt')) {
                $previous[$id] = $pending
            }
        }
    }

    $retained = 0
    $resolved = New-WinstOrdinalDictionary
    $merged = @(foreach ($app in $Apps) {
        $id = Get-EntryString -Entry $app -Key 'id'
        $old = $previous[$id]
        if (-not $app['ok'] -and (Get-EntryBool -Entry $old -Key 'ok')) {
            # 解析失败时保留上次成功的整个计划，只有尝试时间和失败说明需要更新。
            $reason = [string]$app['error']
            $kept = Copy-WinstObjectShallow -InputObject $old
            $notes = @(Get-EntryArray -Entry $old -Key 'notes')
            $notes += ('本次刷新检测失败（{0}），已保留上次成功结果' -f $reason)
            $kept['notes'] = $notes
            $kept['lastResolveError'] = $reason
            $kept['resolvedAt'] = $app['resolvedAt']
            Write-Host ('    ! {0} 本次检测失败，已保留上次成功结果（{1}）' -f $app['name'], $reason) -ForegroundColor Yellow
            $app = $kept
            $retained++
        } else {
            $version = Get-WinstObservedSourceVersion -Plan $app
            $observation = Get-EntryValue -Entry $old -Key 'versionObservation'
            if ($version -and (-not $observation -or -not (Get-WinstVersionFirstSeenAt -Plan $old -Version $version))) {
                $observation = [ordered]@{ version = $version; firstSeenAt = $app['resolvedAt'] }
            }
            # 未取到明确版本时保留原观测记录，不将旧版本回填到当前计划。
            if ($observation) { $app['versionObservation'] = $observation }
        }
        if ($OnlySet) { $resolved[$id] = $app } else { $app }
    })

    if ($OnlySet) {
        # 按本次清单顺序保留未参与解析的已有条目，清退已移除的 id。
        $merged = @(foreach ($entry in $Entries) {
            $id = Get-EntryString -Entry $entry -Key 'id'
            if ($resolved.Contains($id)) { $resolved[$id] }
            elseif ($previous.Contains($id)) { $previous[$id] }
        })
    }
    return @{ Apps = $merged; Retained = $retained; Resolved = $resolved.psbase.Count }
}
