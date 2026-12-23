#Requires -Version 5.1

function Get-WinstRestoreArguments {
    <#
    .SYNOPSIS
        按名称跳过已有项，保留包名与已转义的独立参数之间的对应关系。
    #>
    param($Install, [System.Collections.IDictionary]$Before, [System.Collections.IDictionary]$Existing)

    $arguments = New-WinstOrdinalDictionary
    foreach ($name in $Before.psbase.Keys) {
        if ($null -ne $Existing -and $Existing.Contains($name)) { continue }
        if ($Install.version -eq 'original') {
            $value = $name + $Install.append.versionSeparator + $Before[$name]
        } else {
            $value = $name + $Install.append.lastSuffix
        }
        if (-not (Test-WinstArgumentSafe -Value $value)) { throw ('恢复参数含双引号或控制字符：' + $name) }
        $arguments[$name] = Format-WinstCommandArgument -Value $value
    }
    return $arguments
}
