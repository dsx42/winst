#Requires -Version 5.1

function Invoke-WinstCommandList {
    <#
    .SYNOPSIS
        执行一组清单命令（postInstall / uninstall.commands / 软件包恢复共用）：[{ exe, args, timeoutSec, requireAdmin }]。
    .DESCRIPTION
        - exe / args 都支持 {installDir} / {installRoot} 占位符与 %VAR% 环境变量引用（如 MPC-VR 用
          %SystemRoot%\System32\regsvr32.exe 按 "{installDir}\MpcVideoRenderer64.ax" 注册 / 注销滤镜）；
          两处都在启动前展开——args 不展开占位符会让 regsvr32 收到字面量路径，LoadLibrary 失败（退出码 3）；
        - requireAdmin: true —— 这一步必须提权时先检查当前进程是不是管理员，不是就给出明确提示、不启动命令
          （如 MPC-VR 用 regsvr32 注册 / 注销 DirectShow 滤镜）；
        - 起进程用 ProcessStartInfo（等价于 `-NoNewWindow`）：子进程**继承当前控制台**，命令自己的输出
          （pip 的进度 / regsvr32 的报错之类）照常显示在界面上。退出码必须能可靠读到——
          `Start-Process -PassThru` 不带 `-Wait` 时再手动 `WaitForExit()`，`$p.ExitCode` 恒为 `$null`，
          于是 `$null -ne 0` 恒真、退出码 0 的命令被误判成失败（消息里还会渲染出空的「退出码 」）；
          无法取得退出码时返回失败，要求用户核实执行结果。
        $Label 用于拼错误消息与提示行（「安装后」/「卸载」），便于用户看出是哪一步。
    .OUTPUTS
        @{ Ok; Error }
    #>
    param(
        [Parameter(Mandatory = $true)]$Commands,
        [string]$Label,
        [string]$InstallDir,
        [string]$InstallRoot,
        [switch]$ShowCommand,
        [string]$RestoreArguments
    )

    $successCodes = @(0, 1641, 3010)
    if ($RestoreArguments) { $successCodes = @(0) }
    foreach ($command in @($Commands)) {
        try {
            $expanded = Resolve-WinstPlanCommand -Command $command -InstallDir $InstallDir -InstallRoot $InstallRoot -Label $Label -SafeRelative:([bool]$RestoreArguments)
        } catch {
            return @{ Ok = $false; Error = $_.Exception.Message }
        }
        $exePath = $expanded.Exe
        $timeoutSec = $expanded.TimeoutSec
        $argsText = $expanded.Arguments
        # 动态参数已逐项转义，固定模板展开完再追加，包名中的环境变量和占位符保留原文。
        if ($RestoreArguments) {
            if ($argsText) { $argsText += ' ' }
            $argsText += $RestoreArguments
        }

        # 起进程：UseShellExecute = false + 不设 CreateNoWindow = 子进程继承当前控制台，
        # 命令的输出要照常显示在界面上。
        # 必须用 ProcessStartInfo 直接读取退出码：`Start-Process -PassThru` 的 ExitCode 可能为 $null，
        # 会让退出码 0 的命令被误判为失败
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $exePath
        if ($argsText) { $psi.Arguments = $argsText }
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $false
        try {
            if ($ShowCommand) { Write-Host (('    正在执行{0}: {1} {2}' -f $Label, $exePath, $argsText).TrimEnd()) -ForegroundColor Gray }
            $p = [Diagnostics.Process]::Start($psi)
        } catch {
            return @{ Ok = $false; Error = ('执行{0}失败：{1}' -f $Label, $_.Exception.Message) }
        }

        try {
            if (-not $p.WaitForExit($timeoutSec * 1000)) {
                # 只 Kill 主进程会留下子进程占住安装目录：按进程树结束（与 Invoke-WinstCapturedCommand 同一口径）
                try { $null = & taskkill.exe /PID $p.Id /T /F 2>&1 } catch { }
                try { $p.Kill() } catch { }
                try { $null = $p.WaitForExit(5000) } catch { }
                return @{ Ok = $false; Error = ('{0}超时（{1} 秒）：{2} {3}' -f $Label, $timeoutSec, $exePath, $argsText) }
            }
            try { $exitCode = $p.ExitCode } catch { $exitCode = $null }
            if ($null -eq $exitCode) {
                return @{ Ok = $false; Error = ('无法读取{0}的退出码，无法确认执行成功：{1}' -f $Label, $exePath) }
            } elseif ($successCodes -notcontains [int]$exitCode) {
                # 普通命令接受重启码，软件包恢复必须正常退出。
                return @{ Ok = $false; Error = ('{0}失败（退出码 {1}）：{2} {3}' -f $Label, $exitCode, $exePath, $argsText) }
            }
        } finally {
            try { $p.Dispose() } catch { }
        }
    }
    # 清单命令常写注册表 / 环境变量（regsvr32、安装器自带参数等）：让系统快照失效，后续检测读到真实状态
    Reset-WinstSystemCache
    return @{ Ok = $true; Error = '' }
}
