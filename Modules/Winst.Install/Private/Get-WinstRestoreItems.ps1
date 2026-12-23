#Requires -Version 5.1

function Get-WinstRestoreItems {
    <#
    .SYNOPSIS
        隔离运行 restoreOnUpdate.list，只有命令执行成功时才从标准输出读取恢复项目。
    #>
    param($List, [string]$InstallDir, [string]$InstallRoot, [switch]$Before, [switch]$Quiet, [switch]$Offline)

    $command = Resolve-WinstPlanCommand -Command $List -InstallDir $InstallDir -InstallRoot $InstallRoot -Label '恢复查询' -SafeRelative
    $result = Invoke-WinstCapturedCommand -FilePath $command.Exe -Arguments $command.Arguments -TimeoutMs ($command.TimeoutSec * 1000)
    if (-not $result.Ok) { throw ('恢复查询失败：' + $result.Error) }
    if ($null -eq $result.ExitCode) { throw '无法读取恢复查询的退出码' }
    if ($result.ExitCode -ne 0) {
        throw ('恢复查询失败（退出码 {0}）：{1} {2}' -f $result.ExitCode, $command.Exe, $result.ErrText).TrimEnd()
    }

    $items = ConvertFrom-WinstRestoreJson -Text $result.Text -List $List -Before:$Before
    if ($Before -and $items.psbase.Count) {
        if (-not $Quiet) {
            Write-Host '    获取已安装的软件包'
            foreach ($name in $items.psbase.Keys) { Write-Host ('      {0}    {1}' -f $name, $items[$name]) }
        }
        if ($Offline) { throw '离线模式无法确认软件包可恢复，已停止更新，旧安装目录保持不变。' }
    }
    return $items
}
