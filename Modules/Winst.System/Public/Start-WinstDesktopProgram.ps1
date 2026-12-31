#Requires -Version 5.1

function Start-WinstDesktopProgram {
    <#
    .SYNOPSIS
        通过当前桌面的资源管理器异步打开主程序。已在运行时返回假，已发送打开请求时返回真。
    #>
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-WinstArgumentSafe -Value $Path) -or $Path -notmatch '^[a-z]:[\\/]' -or
        -not (Test-Path -LiteralPath $Path -PathType Leaf -ErrorAction Stop) -or
        (Test-WinstPathHasReparsePoint -Path $Path -Root ([IO.Path]::GetPathRoot($Path)))) {
        throw ('主程序不存在或路径不安全：{0}' -f $Path)
    }

    # 只比较主程序完整路径，忽略已被安装器重新拉起的其它助手和服务。
    foreach ($proc in @(Get-WinstProcessSnapshot)) {
        if ($proc['Path'] -ieq $Path) { return $false }
    }

    $program = $Path
    $arguments = ''
    if ($Path -match '\.ps1$') {
        $program = Join-WinstPath $PSHOME 'powershell.exe'
        $arguments = '-NoProfile -File ' + (Format-WinstCommandArgument -Value $Path)
    } elseif ($Path -notmatch '\.(exe|cmd|bat|com)$') {
        throw '主程序不是可直接启动的程序或脚本'
    }

    # 从桌面窗口取得原登录用户的 Shell，不能在提权的 winst 中直接启动程序。
    if (-not [Environment]::UserInteractive) { throw '当前没有可用的交互桌面' }
    $shell = New-Object -ComObject Shell.Application -ErrorAction Stop
    $location = 0
    $root = $null
    $handle = 0
    # SWC_DESKTOP = 8，SWFO_NEEDDISPATCH = 1。
    $desktop = $shell.Windows().FindWindowSW([ref]$location, [ref]$root, 8, [ref]$handle, 1)
    if (-not $desktop -or -not $desktop.Document.Application) { throw '无法连接当前桌面的资源管理器' }
    $null = $desktop.Document.Application.ShellExecute($program, $arguments, [IO.Path]::GetDirectoryName($Path), 'open', 1)
    return $true
}
