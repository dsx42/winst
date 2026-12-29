#Requires -Version 5.1

function Get-WinstActiveDownloads {
    # 每次必需项失败时重新取并集。不改动共享会话，仍然可用的目标可继续使用它。
    param($Batch, $Requests)

    $active = @{
        Sessions = New-WinstOrdinalDictionary
        Files = New-WinstOrdinalDictionary
        Locations = New-WinstOrdinalDictionary
    }
    :request foreach ($item in $Requests) {
        foreach ($key in $item.Required.Keys) {
            if ($Batch.Sessions[$key].Failure) { continue request }
        }
        foreach ($key in $item.Files.Keys) {
            $file = $item.Files[$key]
            # 一批共用一个缓存根目录。id 区分大小写，同目录内的文件名按 Windows 规则匹配。
            if (-not $active.Locations.Contains($file.Id)) {
                $active.Locations[$file.Id] = New-WinstOrdinalDictionary -IgnoreCase
            }
            $names = $active.Locations[$file.Id]
            if (-not $names.Contains($file.Name)) {
                $names[$file.Name] = @{ First = $key; Writer = ''; Conflict = $false }
            }
            $location = $names[$file.Name]
            if (-not $location.First.Equals($key)) { $location.Conflict = $true }
            # 连续引用共用一份文件。中途被另一身份替换后再次使用时，仍须用原会话取包。
            if (-not $active.Files.Contains($key)) { $active.Files[$key] = 0 }
            if (($file.NeedDownload -or $location.Writer) -and -not $location.Writer.Equals($key)) {
                $active.Files[$key]++
                $location.Writer = $key
            }
        }
        foreach ($keys in @($item.Required, $item.Tools)) {
            foreach ($key in $keys.Keys) {
                $session = $Batch.Sessions[$key]
                if (-not $session.Failure -and $active.Files[$key]) { $active.Sessions[$key] = $session }
            }
        }
    }
    return $active
}
