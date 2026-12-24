#Requires -Version 5.1

function Invoke-WinstUninstallRegistryKey {
    <#
    .SYNOPSIS
        按**卸载键路径**运行系统安装记录里的那条卸载程序（用于只移除某个旧版本）。
    .DESCRIPTION
        与 Invoke-WinstRunUninstaller 的区别：那个按名称规则命中全部记录（会把所有版本一起卸掉），
        这里只针对一条具体记录——升级后旧版本还留在系统里时，用户可能只想清掉旧的。

        执行前重新回读该键（记录可能已被其它卸载动作连带移除），按 Resolve-WinstUninstallerCommand
        解析命令、校验路径与参数后运行。MsiExec 返回 1605（产品不存在）视为已移除。
    .OUTPUTS
        @{ Ok; Missing; Cancelled; NeedRestart; RestartInitiated; Error }
    #>
    param([string]$KeyPath, [string]$ExtraArgs = '', [switch]$Quiet)

    $result = @{ Ok = $false; Missing = $false; Cancelled = $false; NeedRestart = $false; RestartInitiated = $false; Error = '' }

    if (-not $KeyPath) { $result.Missing = $true; $result.Error = '缺少卸载记录'; return $result }
    # 只允许卸载记录分支下的键：KeyPath 虽然来自注册表枚举，但脏数据 / 被改过的值不能拿去执行

    try { $props = Read-WinstUninstallRegistryEntry -KeyPath $KeyPath } catch { $result.Error = ('读取卸载记录失败：{0}' -f $_.Exception.Message); return $result }
    if ($null -eq $props) { $result.Missing = $true; $result.Error = '这条安装记录已经不存在'; return $result }

    $commandLine = Get-EntryString -Entry $props -Key 'UninstallString'
    if (-not $commandLine) { $result.Missing = $true; $result.Error = '这条安装记录里没有卸载命令'; return $result }

    $command = Resolve-WinstUninstallerCommand -CommandLine $commandLine -ExtraArgs $ExtraArgs
    if (-not $command.Ok) {
        $result.Missing = [bool]$command.Missing
        $result.Error = [string]$command.Error
        return $result
    }
    $isMsiExec = ([IO.Path]::GetFileName([string]$command.Exe) -ieq 'msiexec.exe')
    if ($isMsiExec) {
        $systemMsiPaths = @('System32','SysWOW64','Sysnative') | ForEach-Object { Join-WinstPath $env:SystemRoot ($_ + '\msiexec.exe') }
        $isMsiExec = ($systemMsiPaths -icontains [string]$command.Exe)
    }

    if (-not $Quiet) { Write-Host ('    正在运行卸载程序: {0}' -f $command.Command) -ForegroundColor Gray }
    $process = $null
    try {
        # 只等卸载程序本身：`-Wait` 会等待整个进程树，卸载器留下的辅助进程不退出时就会一直卡在这里。
        $params = @{ FilePath = [string]$command.Exe; PassThru = $true }
        if ([string]$command.Args) { $params['ArgumentList'] = [string]$command.Args }
        $process = Start-Process @params
        if ($null -eq $process) {
            $result.Error = '读不到卸载程序退出码，未确认卸载成功（如已手动卸载，可加 --force 只移除安装记录）'
            return $result
        }
        # 等待前保留句柄，确保 Windows PowerShell 5.1 能读取已退出进程的退出码。
        $null = $process.Handle
        $process.WaitForExit()
        $exitCode = $process.ExitCode
    } catch {
        $result.Error = ('运行卸载程序失败：{0}' -f $_.Exception.Message)
        return $result
    } finally {
        if ($null -ne $process) { $process.Dispose() }
    }
    if ($null -eq $exitCode) {
        # [int]$null 会得到 0（= 成功），随后台账被移除而程序还在：
        # 读不到退出码必须明确报错，不能猜成功（与 Invoke-WinstRunUninstaller 同一口径）
        $result.Error = '读不到卸载程序退出码，未确认卸载成功（如已手动卸载，可加 --force 只移除安装记录）'
        return $result
    }
    $exitCode = [int]$exitCode

    if ($isMsiExec -and $exitCode -in @(3010,1641)) {
        $result.Ok = $true
        $result.NeedRestart = $true
        $result.RestartInitiated = ($exitCode -eq 1641)
        return $result
    }
    if (($isMsiExec -and $exitCode -eq 1605) -or $exitCode -eq 0) {
        # 1605 = 产品未安装（已被上一条卸载连带移除）→ 视为已移除
        $result.Ok = $true
        return $result
    }
    $result.Cancelled = ($exitCode -eq 1602 -and $isMsiExec)
    $result.Error = ('卸载程序返回失败（退出码 {0}）' -f $exitCode)
    return $result
}
