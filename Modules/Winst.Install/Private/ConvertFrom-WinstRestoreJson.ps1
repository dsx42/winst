#Requires -Version 5.1

function ConvertFrom-WinstRestoreJson {
    <#
    .SYNOPSIS
        读取恢复查询的 JSON 数组，按名称返回区分大小写的版本字典。
    .DESCRIPTION
        where 仅筛选旧环境中待恢复的项目。判断已有项目和复查时使用新环境的完整列表。
    #>
    param([string]$Text, $List, [switch]$Before)

    $label = 'restoreOnUpdate.list'
    if ([string]::IsNullOrWhiteSpace($Text)) { throw '恢复查询没有返回 JSON' }
    try { $rows = ConvertFrom-Json -InputObject $Text -ErrorAction Stop }
    catch { throw ('恢复查询的 JSON 解析失败：' + $_.Exception.Message) }

    $jsonPath = Get-EntryString -Entry $List -Key 'jsonPath'
    if ($jsonPath) {
        $found = Get-JsonNodeValue -Node $rows -Key $jsonPath
        if (-not $found.Ok) { throw "$label.jsonPath 找不到路径：$jsonPath" }
        $rows = $found.Node
    }
    if ($rows -isnot [array]) { throw "$label 选取的 JSON 节点必须是数组" }

    $conditions = @()
    if ($Before) { $conditions = @(Get-WinstEntryPairs -Entry (Get-EntryValue -Entry $List -Key 'where')) }
    $itemPath = Get-EntryString -Entry $List -Key 'itemPath'
    $items = New-WinstOrdinalDictionary
    for ($index = 0; $index -lt $rows.Length; $index++) {
        $row = $rows[$index]
        $itemLabel = "$label[$index]"
        $selected = $true
        foreach ($pair in $conditions) {
            $key = [string]$pair[0]
            $found = Get-JsonNodeValue -Node $row -Key $key
            if (-not $found.Ok) { throw "$itemLabel 找不到 where 字段：$key" }
            if ($found.Node -is [array] -or $found.Node -is [pscustomobject]) { throw "$itemLabel 的 where 字段 $key 必须是标量" }
            if (-not (Test-WinstJsonValueEqual -Left $found.Node -Right $pair[1])) { $selected = $false }
        }
        if (-not $selected) { continue }

        if ($itemPath) {
            $found = Get-JsonNodeValue -Node $row -Key $itemPath
            if (-not $found.Ok) { throw "$itemLabel 找不到 itemPath 路径：$itemPath" }
            $row = $found.Node
        }
        if ($row -isnot [pscustomobject]) { throw "$itemLabel 必须为对象" }
        foreach ($field in 'name', 'version') {
            $prop = $row.PSObject.Properties[$field]
            if (-not $prop -or $prop.Value -isnot [string] -or -not $prop.Value -or $prop.Value.Trim() -cne $prop.Value) {
                throw "$itemLabel.$field 必须为首尾不含空白的非空文本"
            }
            if (-not (Test-WinstArgumentSafe -Value $prop.Value)) { throw "$itemLabel.$field 含有双引号或控制字符" }
        }
        if ($row.name.StartsWith('-')) { throw "$itemLabel.name 不能以 - 开头" }
        if ($items.Contains($row.name)) { throw "$label 中的项目名称重复：$($row.name)" }
        $items[$row.name] = $row.version
    }
    return $items
}
