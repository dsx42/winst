#Requires -Version 5.1

function Test-WinstBotChallengePending {
    <#
    .SYNOPSIS
        判断页面是否停在「人机校验控件尚未通过」的状态（页面本身是正常页面，不是挑战中转页）。
    .DESCRIPTION
        与 Test-WinstBotChallengePage 分工不同：那个认「整页就是挑战中转页」，本函数认「页面正常渲染，
        但内嵌的校验控件还没通过」——典型如 Cloudflare Turnstile：控件已在页面里、尺寸为 0、响应令牌为空，
        依赖它的内容（下载按钮）因此永不渲染。

        此时按清单规则匹配只会得出「没有找到符合条件的下载按钮 / 页面结构变了」，把被拦住误报成
        清单写错。调用方据此把原因改成「要求人机验证」。

        只在**已经匹配失败**的路径上使用，不用来提前放弃：校验控件通过后页面照常可用，
        提前判失败会漏掉能正常取址的页面。
    .OUTPUTS
        [bool]
    #>
    param([string]$Html)

    if (-not $Html) { return $false }
    $probe = $Html
    if ($probe.Length -gt 65536) { $probe = $probe.Substring(0, 65536) }

    # Turnstile 的响应令牌写在隐藏 input 里：控件存在而令牌为空，说明校验还没通过。
    $widget = [regex]::Match($probe, '(?is)<input\b[^>]*\bid\s*=\s*(?:"[^"]*cf-chl-widget[^"]*"|''[^'']*cf-chl-widget[^'']*''|[^\s>]*cf-chl-widget[^\s>]*)[^>]*>')
    if (-not $widget.Success) { return $false }
    $value = Get-HtmlAttributeValue -Attributes $widget.Value -Name 'value'
    return (-not $value -or -not $value.Trim())
}
