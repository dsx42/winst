#Requires -Version 5.1

function Resolve-WinstPlanCommand {
    <#
    .SYNOPSIS
        在启动清单命令前展开固定参数，统一检查程序路径、权限和超时时间。
    #>
    param($Command, [string]$InstallDir, [string]$InstallRoot, [string]$Label, [switch]$SafeRelative)

    $expanded = Expand-WinstPlanCommand -Command $Command -InstallDir $InstallDir -InstallRoot $InstallRoot -SafeRelative:$SafeRelative
    $exe = $expanded.Exe
    if (-not $expanded.PathSafe -or -not $exe) { throw ('{0}的程序路径为空或含双引号、控制字符：{1}' -f $Label, $exe) }
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw ('{0}要执行的程序不存在：{1}' -f $Label, $exe) }
    if ($SafeRelative -and -not (Test-WinstArgumentTemplateSafe -Value $expanded.Arguments)) {
        throw ('{0}展开后的参数含有控制字符或未闭合的双引号：{1}' -f $Label, $exe)
    }
    if (-not $SafeRelative -and $expanded.Arguments -match '[\x00-\x1F]') { throw ('{0}的参数含有换行等控制字符，已拒绝执行：{1}' -f $Label, $exe) }
    if ((Get-EntryBool -Entry $Command -Key 'requireAdmin') -and -not (Test-WinstIsAdministrator)) {
        throw ('{0}需要管理员权限：{1} {2}；请以管理员身份运行 winst 后重试' -f $Label, $exe, $expanded.Arguments)
    }
    $timeoutSec = Get-EntryInt -Entry $Command -Key 'timeoutSec' -Default 600
    if ($timeoutSec -le 0) { $timeoutSec = 600 }
    if ($timeoutSec -gt 2147483) { throw ('{0}的超时时间过长：{1} 秒' -f $Label, $timeoutSec) }
    return @{ Exe = $exe; Arguments = $expanded.Arguments; TimeoutSec = $timeoutSec }
}
