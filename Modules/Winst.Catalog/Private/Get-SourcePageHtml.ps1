#Requires -Version 5.1

function Get-SourcePageHtml {
    <#
    .SYNOPSIS
        抓取来源页面（page 源的下载页 / direct 源的版本页）：IWR + 浏览器式请求头，或 fetchWith: browser 的系统浏览器。
    .OUTPUTS
        @{ Ok; Html; Anchors; Notes; Error }
    #>
    param([hashtable]$Context, $Source, [string]$PageUrl, [string]$Label, [Collections.ArrayList]$Sessions)

    $result = @{ Ok = $false; Session = $null; Html = ''; BaseUrl = $PageUrl; Anchors = @(); Notes = @(); Error = '' }
    try { Assert-WinstHttpUrl -Url $PageUrl -Label $Label }
    catch { $result.Error = $_.Exception.Message; return $result }

    # 缺省走 IWR + 浏览器式请求头（部分站点按 UA 拒绝自动化请求）；声明 fetchWith: browser 时改用系统自带的
    # Microsoft Edge 抓取——IWR / curl 在客户端特征层面被整体拒绝的站点只能用这条路
    $fetchWith = (Get-EntryString -Entry $Source -Key 'fetchWith').Trim().ToLowerInvariant()

    if ($fetchWith -eq 'browser') {
        $browserPage = Get-WinstBrowserPageHtml -Context $Context -Url $PageUrl -Sessions $Sessions
        if (-not $browserPage.Ok) {
            $result.Error = ('无法用系统浏览器打开{0} {1}：{2}' -f $Label, $PageUrl, $browserPage.Error)
            return $result
        }
        $result.Ok = $true
        $result.Session = $browserPage['Session']
        if ($browserPage['BaseUrl']) { $result.BaseUrl = $browserPage.BaseUrl }
        $result.Html = [string]$browserPage.Html
        $result.Anchors = @(Get-HtmlAnchorList -Html $result.Html)
        $result.Notes += ('{0}由系统浏览器（{1}）抓取。' -f $Label, [string]$browserPage.Engine)
        return $result
    }

    try {
        $response = Invoke-WinstHttpRequest -Uri $PageUrl -Context $Context -Headers (Get-WinstBrowserHeaders -Uri $PageUrl)
    } catch {
        $result.Error = ('无法打开{0} {1}：{2}' -f $Label, $PageUrl, $_.Exception.Message)
        return $result
    }
    # IWR 通道没有浏览器会话可以等校验放行：拿到人机校验页就如实报被拦，不当正常页面继续匹配。
    if (Test-WinstBotChallengePage -Html ([string]$response.Content)) {
        $result.Error = ('{0} {1} 要求人机验证，自动抓取没有通过；可改用 fetchWith: browser 让系统浏览器处理校验。' -f $Label, $PageUrl)
        return $result
    }
    $result.Ok = $true
    if ($response.FinalUri) { $result.BaseUrl = $response.FinalUri }
    $result.Html = [string]$response.Content
    $result.Anchors = @($response.Links)
    return $result
}
