#Requires -Version 5.1

function Write-WinstInstallTargetResult {
    <#
    .SYNOPSIS
        按安装结果分五种输出（取消 / 预览 / 成功 / 跳过 / 失败），跳过原因避免重复打印。
    .DESCRIPTION
        失败时**必须有原因**：Error 与 Message 都为空说明流程在某处静默返回了失败，
        这里补一句兜底说明，避免界面上只看到「失败 1」却没有任何线索。

    #>
    param($Install, [bool]$SkipReasonShown, [string]$Id)

    if ($Install.Cancelled) {
        Write-Host ('  已取消: {0}' -f $Install.Message) -ForegroundColor DarkGray
    } elseif ($Install.Preview) {
        if ($Install.Message) { Write-Host ('  {0}' -f $Install.Message) -ForegroundColor Cyan }
    } elseif ($Install.Ok -and -not $Install.Skipped) {
        if ($Install.Message) { Write-Host ('  {0}' -f $Install.Message) -ForegroundColor Green }
        if ($Install['ReopenNote']) { Write-Host ('    {0}' -f $Install['ReopenNote']) -ForegroundColor DarkGray }
    } elseif ($Install.Skipped) {
        if (-not $SkipReasonShown) {
            Write-Host ('  已跳过: {0}' -f $Install.Message) -ForegroundColor DarkYellow
        }
    } else {
        $reason = [string]$Install.Error
        if (-not $reason) { $reason = [string]$Install.Message }
        if (-not $reason) { $reason = '安装流程没有给出原因（可用 --verbose 重试以取得更多信息）' }
        if ($Id) { $reason = ('{0}：{1}' -f $Id, $reason) }
        Write-Host ('  失败: {0}' -f $reason) -ForegroundColor Red
    }
}
