#Requires -Version 5.1

function Invoke-WinstRestoreOnUpdate {
    <#
    .SYNOPSIS
        普通安装后命令成功后，恢复更新前选中的软件包，用完整列表核对结果。
        逐项失败不影响后续命令。批量命令失败仍复查，不把总退出码当成每项的安装结果。
    #>
    param($Restore, [System.Collections.IDictionary]$Before, [string]$InstallDir, [string]$InstallRoot, [switch]$Quiet)

    $install = $Restore.install
    if (-not $Quiet) { Write-Host ('    恢复软件包（{0}）' -f (Format-WinstRestorePolicy -Install $install)) }

    $query = @{ List = $Restore.list; InstallDir = $InstallDir; InstallRoot = $InstallRoot }
    $existing = $null
    if ($install.type -eq 'missing') {
        $existing = Get-WinstRestoreItems @query
    }
    $targets = Get-WinstRestoreArguments -Install $install -Before $Before -Existing $existing
    $actual = $existing
    $errors = New-Object 'System.Collections.Generic.List[string]'
    $batchFailed = $false
    $failedCommands = New-WinstOrdinalDictionary
    if ($targets.psbase.Count) {
        $run = @{ Commands = @($install); Label = '恢复软件包'; InstallDir = $InstallDir; InstallRoot = $InstallRoot }
        if ($install.append.batch) {
            $result = Invoke-WinstCommandList @run -RestoreArguments ($targets.psbase.Values -join ' ')
            if (-not $result.Ok) {
                $batchFailed = $true
                $errors.Add($result.Error)
            }
        } else {
            foreach ($name in $targets.psbase.Keys) {
                $result = Invoke-WinstCommandList @run -RestoreArguments $targets[$name]
                if (-not $result.Ok) {
                    $failedCommands[$name] = $true
                    $errors.Add($result.Error)
                }
            }
        }
        try { $actual = Get-WinstRestoreItems @query }
        catch {
            $errors.Add(('无法复查软件包（{0}）：{1}' -f ($targets.psbase.Keys -join '、'), $_.Exception.Message))
            throw ($errors -join '；')
        }
    }

    $ok = 0
    $skipped = 0
    $failed = New-Object 'System.Collections.Generic.List[string]'
    foreach ($name in $Before.psbase.Keys) {
        $old = $Before[$name]
        $new = $actual[$name]
        $reason = ''
        if ($failedCommands.Contains($name)) { $reason = '安装命令失败' }
        elseif (-not $new) { $reason = '未找到' }
        elseif ($targets.Contains($name) -and $install.version -eq 'original' -and $old -cne $new) { $reason = '版本不符' }

        if ($reason) {
            $failed.Add($name)
            if (-not $new) { $new = '缺失' }
            if (-not $Quiet) { Write-Host ('      × {0}    {1} → {2}（{3}）' -f $name, $old, $new, $reason) -ForegroundColor Red }
        } elseif ($batchFailed -and $targets.Contains($name)) {
            if (-not $Quiet) { Write-Host ('      ? {0}    {1} → {2}（批量命令失败，仅显示检出版本）' -f $name, $old, $new) -ForegroundColor DarkYellow }
        } elseif (-not $targets.Contains($name)) {
            $skipped++
            if (-not $Quiet) { Write-Host ('      - {0}    {1} → {2}（已存在，跳过）' -f $name, $old, $new) -ForegroundColor DarkGray }
        } else {
            $ok++
            if (-not $Quiet) { Write-Host ('      √ {0}    {1} → {2}' -f $name, $old, $new) -ForegroundColor Green }
        }
    }
    if ($batchFailed -and -not $Quiet) {
        Write-Host ('    批量恢复失败，实际检出版本如上，跳过 {0} 个，缺失或版本不符 {1} 个' -f $skipped, $failed.Count) -ForegroundColor Red
    } elseif (-not $Quiet) {
        Write-Host ('    软件包复查：通过 {0} 个，跳过 {1} 个，失败 {2} 个' -f $ok, $skipped, $failed.Count)
    }
    if ($failed.Count) { $errors.Add('未能确认恢复成功：' + ($failed -join '、')) }
    if ($errors.Count) { throw ($errors -join '；') }
}
