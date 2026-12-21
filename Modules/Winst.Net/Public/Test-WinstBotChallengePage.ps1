#Requires -Version 5.1

function Test-WinstBotChallengePage {
    <#
    .SYNOPSIS
        判断一段 HTML 是不是「站点的人机校验页」，而不是真正的下载页内容。
    .DESCRIPTION
        抓页面（IWR / 无头浏览器 DOM）拿到人机校验页时，页面里没有下载按钮，但结构看起来是
        一份完整的 HTML。继续按清单规则匹配只会得出「下载页上没有找到符合条件的下载按钮；
        可能是页面结构变更，需要更新软件源」——把「被拦住」误报成「清单写错」，用户会去改
        一份本来正确的清单。

        只认人机校验**中转页**自己的标记（Cloudflare 挑战平台的脚本与表单、页面标题
        「Just a moment」），不按「页面里出现了 cloudflare 字样」或「页面嵌了验证码组件」这类宽泛
        特征判断：站点页脚常带 CDN 标识，真实下载页也可能内嵌验证码组件（那种页面照样能取到
        下载地址），宽泛匹配会把正常页面误判成挑战页而放弃取址。
    .OUTPUTS
        [bool]
    #>
    param([string]$Html)

    if (-not $Html) { return $false }
    # 只看前 64 KB：挑战页的标记都在 <head> 与首屏脚本里，全文扫描对大页面是浪费。
    $probe = $Html
    if ($probe.Length -gt 65536) { $probe = $probe.Substring(0, 65536) }

    foreach ($marker in @(
        '/cdn-cgi/challenge-platform/',
        'cf_chl_opt',
        '__cf_chl_',
        'name="cf-chl-bypass"',
        'data-cf-challenge'
    )) {
        if ($probe.IndexOf($marker, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
    }

    # 挑战页的 <title> 固定是「Just a moment...」。
    $title = [regex]::Match($probe, '(?is)<title[^>]*>(.*?)</title>')
    if ($title.Success -and $title.Groups[1].Value.Trim() -match '^(?i)just a moment') { return $true }

    return $false
}
