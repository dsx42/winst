#Requires -Version 5.1

function Add-WinstTargetDownloads {
    # 同一文件只统计一次。工具与必需包分开登记，工具失败能否继续由实际引导流程判断。
    param($Target, $Planned, [switch]$Tool)

    if (-not $Planned -or -not $Planned['Files']) { return }
    foreach ($key in $Planned.Files.Keys) {
        $file = $Planned.Files[$key]
        if ($file.NeedDownload -or -not $Target.Files.Contains($key)) { $Target.Files[$key] = $file }
    }
    if ($Planned.MainKey) {
        if ($Tool) { $Target.ToolSessions[$Planned.MainKey] = $true }
        else { $Target.RequiredSessions[$Planned.MainKey] = $true }
    }
    foreach ($engine in $Planned['Tools']) {
        Add-WinstTargetDownloads -Target $Target -Planned $engine -Tool
    }
}
