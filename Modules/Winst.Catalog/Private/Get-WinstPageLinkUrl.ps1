#Requires -Version 5.1

function Resolve-WinstAnchorUrl {
    param($Anchor, $Page)

    $href = ([string]$Anchor['Href']).Trim()
    if (-not $href -or $href -match '^(javascript:|mailto:|#)') { return '' }
    try { return ([Uri]::new([Uri]$Page.BaseUrl, $href)).AbsoluteUri } catch { return $href }
}

function Get-WinstPageLinkUrl {
    <#
    .SYNOPSIS
        link 取址：抓下载页 → 按 link 规则匹配锚点（必要时跟随 iframe）→ 按需继续取址或保留中转页。
    .OUTPUTS
        @{ Ok; Error; Url; Html; PageHash; SourceFileName }
    #>
    param($Context, $Source, [string]$PageUrl, $LinkSpec, $ThenClickSpec, $ThenLinkSpec, $FileRule, $Result, $HrefRule, [Collections.ArrayList]$Sessions)

    # 抓页面：缺省走 IWR + 浏览器式请求头（部分站点按 UA 拒绝自动化请求）；声明 fetchWith: browser 时
    # 改用系统自带的 Microsoft Edge 抓取——IWR / curl 在客户端特征层面被整体拒绝的站点只能用这条路，
    # 但页面给出的地址（如 filezilla CDN 带签名的 zip 链接）下载引擎照常能下
    $page = Get-SourcePageHtml -Context $Context -Source $Source -PageUrl $PageUrl -Label '下载页' -Sessions $Sessions
    if (-not $page.Ok) {
        return @{ Ok = $false; Error = [string]$page.Error; Url = ''; Html = ''; PageHash = '' }
    }
    $html = [string]$page.Html
    if ($page.Notes.Count -gt 0) { $Result.Notes += $page.Notes }

    $matchedAnchors = @()
    foreach ($anchor in $page.Anchors) {
        if (Test-AnchorMatches -Anchor $anchor -Spec $LinkSpec -HrefRule $HrefRule) { $matchedAnchors += $anchor }
    }

    # 主页面没有任何命中时，从内嵌页面继续查找。
    if ($matchedAnchors.Count -eq 0) {
        $iframe = Get-WinstPageIframeAnchors -Context $Context -Source $Source -PageUrl $page.BaseUrl -Html $html `
            -LinkSpec $LinkSpec -HrefRule $HrefRule -Result $Result -Sessions $Sessions
        $html = [string]$iframe.Html
        $matchedAnchors = @($iframe.Matched)
    }
    if ($matchedAnchors.Count -eq 0) {
        return @{ Ok = $false; Error = ('在下载页 {1} 上没有找到符合条件（{0}）的下载按钮；可能是页面结构变更，需要更新软件源' -f (Format-LinkSpec -Spec $LinkSpec), $PageUrl); Url = ''; Html = $html; PageHash = '' }
    }

    $sessionByUrl = New-WinstOrdinalDictionary
    $absoluteUrls = @()
    foreach ($anchor in $matchedAnchors) {
        $absolute = Resolve-WinstAnchorUrl -Anchor $anchor -Page $page
        if (-not $absolute) { continue }
        if (-not $sessionByUrl.Contains($absolute)) {
            $sessionByUrl[$absolute] = Get-EntryValue $anchor 'Session' -Default $page.Session
        }
        $absoluteUrls += $absolute
    }
    $absoluteUrls = @(Get-DistinctValues -Values $absoluteUrls)

    $sourceFileName = ''
    if ($Source['thenPasteUrl']) {
        $absoluteUrls = @(foreach ($candidate in $absoluteUrls) {
            $name = Get-WinstTransitFileName -Url $candidate -FileRule $FileRule
            if (-not $name) { continue }
            if (-not $sourceFileName) { $sourceFileName = $name }
            $candidate
        })
        if (-not $sourceFileName) {
            return @{ Ok = $false; Error = '无法从中转页地址唯一确定安全的源文件名，请检查 source.link 和 files[0].file' }
        }
    } elseif ($FileRule) {
        $absoluteUrls = @(Select-WinstUrlByFileRule -Urls $absoluteUrls -FileRule $FileRule)
        if ($absoluteUrls.Count -eq 0) {
            return @{ Ok = $false; Error = ('下载页 {1} 上的链接都不符合「{0}」' -f $FileRule.Source, $PageUrl); Url = ''; Html = $html; PageHash = '' }
        }
    }
    if ($absoluteUrls.Count -eq 0) {
        return @{ Ok = $false; Error = ('在下载页 {1} 上没有提取到下载地址；可能是页面结构变更，需要更新软件源' -f '', $PageUrl); Url = ''; Html = $html; PageHash = '' }
    }
    if ($absoluteUrls.Count -gt 1) {
        $Result.Notes += ('页面上一共找到 {0} 个下载链接，已取第一个' -f $absoluteUrls.Count)
    }

    $downloadUrl = [string]$absoluteUrls[0]
    $session = $sessionByUrl[$downloadUrl]
    $pageHash = ''
    if ($null -ne $ThenClickSpec -or $null -ne $ThenLinkSpec) {
        try { Assert-WinstHttpUrl -Url $downloadUrl }
        catch { return @{ Ok = $false; Error = $_.Exception.Message; Url = ''; Html = $html; PageHash = '' } }
    }

    if ($null -ne $ThenClickSpec) {
        $thenClick = Get-WinstThenClickUrl -Context $Context -Source $Source -PageUrl $PageUrl -IntermediateUrl $downloadUrl `
            -FileRule $FileRule -Result $Result -Sessions $Sessions
        if (-not $thenClick.Ok) { return @{ Ok = $false; Error = [string]$thenClick.Error; Url = ''; Html = $html; PageHash = '' } }
        $downloadUrl = [string]$thenClick.Url
        $session = $thenClick.Session
        $pageHash = [string]$thenClick.PageHash
    }

    if ($null -ne $ThenLinkSpec) {
        $thenLink = Get-WinstThenLinkUrl -Context $Context -Source $Source -TransitUrl $downloadUrl -ThenLinkSpec $ThenLinkSpec `
            -FileRule $FileRule -Result $Result -Sessions $Sessions
        if (-not $thenLink.Ok) { return @{ Ok = $false; Error = [string]$thenLink.Error; Url = ''; Html = $html; PageHash = '' } }
        $downloadUrl = [string]$thenLink.Url
        $session = $thenLink.Session
    }

    try { Assert-WinstHttpUrl -Url $downloadUrl }
    catch { return @{ Ok = $false; Error = $_.Exception.Message; Url = ''; Html = $html; PageHash = '' } }
    return @{ Ok = $true; Session = $session; Error = ''; Url = $downloadUrl; Html = $html; PageHash = $pageHash; SourceFileName = $sourceFileName }
}
