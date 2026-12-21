#Requires -Version 5.1

function Invoke-WinstUpdateSelection {
    <#
    .SYNOPSIS
        显示并读取检查结果页的操作。执行全部或选择性更新，或通知调用方刷新已装软件的来源。
    .OUTPUTS
        @{ Refresh = <bool>; Executed = <bool>; Updated = <int>; Failed = <int> }
    #>
    param([hashtable]$Context, [hashtable]$View)

    $result = @{ Refresh = $false; Executed = $false; Updated = 0; Failed = 0 }
    $updatableIds = @($View.UpdatableIds)
    $entryTexts = @($View.EntryTexts)
    $options = Get-WinstState -Name WinstOptions

    $actions = @{}
    $hints = @()
    if ($updatableIds.Count -gt 0) {
        $actions['u'] = 'all'
        $hints += '输入编号（如 1 3）选择更新'
        $hints += ('u = 全部更新（{0} 个）' -f $updatableIds.Count)
    }
    if (-not ($options -and ($options.Offline -or $options.DryRun))) {
        $actions['s'] = 'refresh'
        $hints += 's = 刷新已装软件的软件源'
    }
    if ($actions.Count -eq 0) { return $result }

    $hints += '回车 / b = 返回'
    Write-Host ''
    Write-Host ('  {0}' -f ($hints -join '；')) -ForegroundColor DarkGray
    if ($updatableIds.Count -gt 0) {
        Write-Host ('  更新方式按「设置 → 更新方式」（{0}）；来源优先安装时用的那个软件源。' -f (Get-WinstUpdateModeName -Context $Context)) -ForegroundColor DarkGray
    }

    $pick = Read-WinstIndexSelection -Prompt '  请选择' -Count $updatableIds.Count -AllowMultiple -Actions $actions
    if ($pick.Action -eq 'refresh') { $result.Refresh = $true; return $result }
    if ($pick.Action -eq 'quit') { Set-WinstQuit; return $result }
    if ($pick.Action -eq 'back') {
        # 用户已经按过一次回车表示返回：跳过菜单的「按回车键返回菜单」
        Write-Host '  已返回。' -ForegroundColor DarkGray
        $null = Set-WinstState -Name WinstSkipMenuPause -Value ($true)
        return $result
    }

    if ($pick.Action -eq 'all') {
        # 全部更新：方式与来源都按默认，**不逐个确认**——列表已在上面完整展示，按 u 即视为对整批的确认；
        # 运行中的软件仍会问一次（不擅自结束用户正在用的程序）。
        Write-Host ''
        Write-Host ('  将更新上面全部 {0} 个软件。' -f $updatableIds.Count) -ForegroundColor Gray
        $done = Invoke-WinstUpdateTargets -Context $Context -Ids @($updatableIds) -Yes -BatchUpdate
        $result.Executed = $true
        $result.Updated = [int]$done.Updated
        $result.Failed = [int]$done.Failed
        return $result
    }

    # 选择性更新：先回显「这次更新哪几个、用什么方式与来源」，确认一次后执行；
    # 确认处输入 c 才逐条走「单独选更新方式与软件源」。
    $selectedIndexes = @($pick.Indexes)
    $targets = @()
    foreach ($index in $selectedIndexes) { $targets += [string]$updatableIds[[int]$index] }

    Write-Host ''
    Write-Host ('  将更新这 {0} 个软件：' -f $targets.Count) -ForegroundColor Cyan
    foreach ($index in $selectedIndexes) {
        Write-Host ('    {0}) {1}' -f ([int]$index + 1), $entryTexts[[int]$index]) -ForegroundColor White
    }
    Write-Host ('  更新方式: {0}' -f (Get-WinstUpdateModeName -Context $Context)) -ForegroundColor DarkGray
    Write-Host '  来源: 安装来源有已确认的更新时优先使用，否则可切换到已确认有更新的软件源。' -ForegroundColor DarkGray

    $custom = $false
    while ($true) {
        $answer = Read-Host '  确认更新？(Y/n；输入 c = 单独选更新方式与软件源)'
        $confirmText = ([string]$answer).Trim()
        if (-not $confirmText) { break }                                              # 回车 = 确认（已明确选过编号）
        if ($confirmText -ieq 'y' -or $confirmText -ieq 'yes') { break }
        if ($confirmText -ieq 'n') { Write-Host '  已取消。' -ForegroundColor DarkGray; return $result }
        if ($confirmText -ieq 'b') {
            # 用户已经按过一次回车表示返回：跳过菜单的「按回车键返回菜单」
            Write-Host '  已返回。' -ForegroundColor DarkGray
            $null = Set-WinstState -Name WinstSkipMenuPause -Value ($true)
            return $result
        }
        if ($confirmText -ieq 'c') { $custom = $true; break }
        Write-Host '  请输入 y（更新）/ n（不更新）/ c（单独选更新方式与软件源）。' -ForegroundColor Yellow
    }

    if (-not $custom) {
        $done = Invoke-WinstUpdateTargets -Context $Context -Ids @($targets) -Yes
        $result.Executed = $true
        $result.Updated = [int]$done.Updated
        $result.Failed = [int]$done.Failed
        return $result
    }

    $loop = Invoke-WinstUpdateCustomLoop -Context $Context -Targets $targets
    $result.Executed = [bool]$loop.Executed
    $result.Updated = [int]$loop.Updated
    $result.Failed = [int]$loop.Failed
    return $result
}
