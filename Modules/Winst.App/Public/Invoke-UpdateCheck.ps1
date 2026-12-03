#Requires -Version 5.1

function Invoke-UpdateCheck {
    <#
    .SYNOPSIS
        按有效期刷新已装软件的版本信息并展示检查结果。
        输入 s 立即刷新已装软件的来源，输入 u 全部更新，输入编号选择性更新。
        刷新或更新后按当前记录重新比较版本，回车或 b 返回。
    #>
    param([hashtable]$Context)

    Write-Section '检查更新'

    $refresh = Update-WinstCheckSources -Context $Context

    while ($true) {
        $check = Invoke-WinstUpdateTargets -Context $Context -Check -Quiet -NoRefresh
        if ($check.Entries.Count -eq 0) { return }
        if ($refresh.Failed -gt 0 -or $refresh.Network) {
            $check.RefreshFailed = [int]$refresh.Failed
            $check.Network = $check.Network -or $refresh.Network
            $check = Write-WinstUpdateExitCode -Result $check -Check -Quiet
            Write-Host '  以下按现有缓存比较，本次未完成全部远端检查。' -ForegroundColor DarkYellow
        }

        $view = Write-WinstUpdateCheckList -Check $check
        $pick = Invoke-WinstUpdateSelection -Context $Context -View $view
        if ($pick.Refresh) {
            $refresh = Update-WinstCheckSources -Context $Context -Force
            continue
        }
        if (-not $pick.Executed) { return }

        if ($pick.Failed -gt 0) {
            Write-Host ''
            Write-Host ('  上一轮：成功 {0} / 失败 {1}。失败的条目仍在下面的列表里，可以重试。' -f $pick.Updated, $pick.Failed) -ForegroundColor DarkYellow
        } elseif ($pick.Updated -gt 0) {
            Write-Host ''
            Write-Host ('  上一轮：成功更新 {0} 个。' -f $pick.Updated) -ForegroundColor Green
        }
    }
}
