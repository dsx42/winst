#Requires -Version 5.1

function Get-WinstRegisteredAppPaths {
    <#
    .SYNOPSIS
        只读指定文件名的 App Paths 默认值，保留用户级与机器级登记供调用方核对冲突。
    #>
    param([string]$Name)

    foreach ($hive in @('HKCU', 'HKLM')) {
        $keyPath = '{0}:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\{1}' -f $hive, $Name
        if (-not (Test-Path -LiteralPath $keyPath -ErrorAction Stop)) { continue }
        $key = Get-Item -LiteralPath $keyPath -ErrorAction Stop
        try {
            $value = $key.GetValue('')
            if ($value) { ConvertTo-WinstDirPath -Text $value }
        } finally {
            $key.Dispose()
        }
    }
}
