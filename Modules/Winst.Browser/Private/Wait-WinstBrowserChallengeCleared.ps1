#Requires -Version 5.1

function Wait-WinstBrowserChallengeCleared {
    <#
    .SYNOPSIS
        页面停在人机校验页时轮询等它自动放行；到截止时间仍在校验页则返回 $true。
    .DESCRIPTION
        校验页随时间自动放行（挑战脚本跑完就跳回原页面），所以先等而不是立刻判失败。
        返回 $true 时调用方必须报「要求人机验证」并停止本次取址：继续按清单规则匹配校验页，
        只会得出「页面结构变了 / 没有符合条件的下载按钮」，把被拦住误报成清单写错。
    .OUTPUTS
        [bool] $true = 到截止时间仍在人机校验页；$false = 已放行，或本来就不是校验页
    #>
    param($Session, [string]$Url, [datetime]$Deadline)

    $html = [string](Get-WinstDevToolsValue -Session $Session -Expression 'document.documentElement.outerHTML')
    if (-not $html -or -not (Test-WinstBotChallengePage -Html $html)) { return $false }

    $challengeDeadline = [DateTime]::UtcNow.AddSeconds(30)
    if ($Deadline -lt $challengeDeadline) { $challengeDeadline = $Deadline }
    while ([DateTime]::UtcNow -lt $challengeDeadline) {
        # 等待期间必须继续抽走 DevTools 事件，否则会话收不到放行后的页面事件；
        # 整体截止时间先到时按「仍在校验页」结束，不把超时抛给调用方。
        try { Wait-WinstDevToolsMessages -Session $Session -Milliseconds 1500 }
        catch { return $true }
        $html = [string](Get-WinstDevToolsValue -Session $Session -Expression 'document.documentElement.outerHTML')
        if (-not $html) { return $false }
        if (-not (Test-WinstBotChallengePage -Html $html)) { return $false }
    }
    return $true
}
