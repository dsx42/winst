#Requires -Version 5.1

function Open-WinstAppAfterInstall {
    <#
    .SYNOPSIS
        强杀后按最终安装计划和目录选择唯一入口，返回供安装结果展示的提示。
    #>
    param($Plan, [string]$InstallDir, [string[]]$KilledPaths, $PreviousEntries)

    $path = ''
    if ((Get-EntryString -Entry $Plan -Key 'type') -eq 'installer') {
        $path = Resolve-WinstInstallerMainProgram -Plan $Plan -InstallDir $InstallDir -KilledPaths $KilledPaths -PreviousEntries $PreviousEntries
    } else {
        $main = Get-WinstMainProgram -Plan $Plan
        if ($main) {
            $resolved = Resolve-WinstSafeChildPath -Root $InstallDir -Child $main -Label '主程序'
            if (-not $resolved.Ok) { throw $resolved.Error }
            $path = $resolved.Path
        }
    }

    if (-not $path) { return '未能确定主程序，已跳过自动打开。' }
    if (-not (Start-WinstDesktopProgram -Path $path)) { return '主程序已在运行。' }
    return ('已请求重新打开主程序 {0}' -f [IO.Path]::GetFileName($path))
}
