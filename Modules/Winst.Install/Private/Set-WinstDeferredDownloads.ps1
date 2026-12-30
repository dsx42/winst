#Requires -Version 5.1

function Set-WinstDeferredDownloads {
    # 一个批次共用一个缓存根目录。文件身份已去重，但同一 id 的同名文件只能共用一个任务位置。
    param($Batch, $Active, [switch]$Direct)

    foreach ($key in $Active.Sessions.Keys) {
        $session = $Active.Sessions[$key]
        $id = $session.Id
        $name = $session.Name
        if ($Active.Locations[$id][$name].Conflict) {
            # 同名冲突必须按原顺序取用，不能因已粘贴直链而提前。
            $session['Priority'] = $false
        } elseif (-not $Direct -or $session.Bootstrap) { continue }

        $session.Deferred = $true
        $session.Remaining = $Active.Files[$key]
        if (-not $Batch.Deferred.Contains($id)) { $Batch.Deferred[$id] = New-WinstOrdinalDictionary -IgnoreCase }
        $group = $Batch.Deferred[$id]
        if (-not $group.Contains($name)) {
            $group[$name] = @{ RecordKey = $session.RecordKey; Sessions = New-WinstOrdinalDictionary; Error = '' }
        }
        $group[$name].Sessions[$key] = $session
    }
}
