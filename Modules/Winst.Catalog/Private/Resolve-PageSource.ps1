#Requires -Version 5.1

function Resolve-PageSource {
    <#
    .SYNOPSIS
        解析 page 源：在详情页锚点中按 link（class / id / text / href）定位下载地址，并识别版本。
    .DESCRIPTION
        取地址有两条路，二选一（同时写会报错）：
        ① source.link —— 页面上的链接就是下载地址（含 fetchWith: browser 抓渲染后的 DOM）；
        ② source.click —— 地址不写在页面里、点了按钮才生成：用无头 Edge 按点击序列点按钮，
           从浏览器上报的下载事件里取地址（fetchWith 可省略，显式声明时只能为 browser）。
        link 命中中转页时，可用 thenLink 再定位链接、thenClick 点击取址，或用 thenPasteUrl
        只保留中转页和源文件名，取包时由用户提供直链。
        header / json / yaml 读取外部版本，package 等待取包。其余方式优先读页面的 versionKey，
        或按 versionKind / versionBetween 从页面或下载地址提取版本，无规则时版本为空。
        files[] 第一条 = 主包：用于在多个候选链接里挑出要下载的文件（file 通配），并可声明校验信息；
        校验值随版本更新的站点可声明 files[0].hashFrom: "page"。取址成功后在同一会话执行已声明的
        source.hashClick。摘要优先按文件名从页面快照就近提取，提取失败时使用点击取得的摘要。
        第 2 条起 = 配套文件：写成带 {version} 的完整地址（url）+ dest，与其它来源一致。
        本函数只做编排，校验 / 取址 / 版本 / 落位各由独立函数承担。
    #>
    param([hashtable]$Context, $Entry, [Collections.ArrayList]$Sessions)

    $result = New-SourceResolveResult -Kind 'page'
    $source = Get-EntryValue -Entry $Entry -Key 'source' -Default $null
    $pageUrl = (Get-EntryString -Entry $source -Key 'pageUrl').Trim()
    if (-not $pageUrl) {
        $result.Error = '软件源里没有填写下载页地址（source.pageUrl）'
        return $result
    }

    # 版本识别规则（versionKind / versionBetween）：与 listing / json / magnet 共用同一套校验
    $versionRule = Get-WinstVersionRule -Source $source
    if (-not $versionRule.Ok) { $result.Error = $versionRule.Error; return $result }

    $versionFrom = (Get-EntryString -Entry $source -Key 'versionFrom').Trim()
    if (-not $versionFrom) { $versionFrom = 'url' }

    # files[] / link / click / thenClick / thenLink / hashClick 的写法校验
    $spec = Get-WinstPageAddressSpec -Source $source -Result $result
    if ($spec.Error) { $result.Error = $spec.Error; return $result }
    $item = $spec.Item
    $declared = @($spec.Declared)
    $fileRule = $spec.FileRule

    $sourceFileName = ''
    if ($null -ne $spec.ClickSpec) {
        $click = Get-WinstPageClickedUrl -Context $Context -Source $source -PageUrl $pageUrl -ClickSpec $spec.ClickSpec `
            -FileRule $fileRule -Item $item -Result $result -Sessions $Sessions
        if (-not $click.Ok) { $result.Error = $click.Error; return $result }
        $html = [string]$click.Html
        $downloadUrl = [string]$click.Url
        $browserPageHash = [string]$click.PageHash
        $session = $click.Session
    } else {
        $link = Get-WinstPageLinkUrl -Context $Context -Source $source -PageUrl $pageUrl -LinkSpec $spec.LinkSpec -HrefRule $spec.HrefRule `
            -ThenClickSpec $spec.ThenClickSpec -ThenLinkSpec $spec.ThenLinkSpec -FileRule $fileRule -Result $result -Sessions $Sessions
        if (-not $link.Ok) { $result.Error = $link.Error; return $result }
        $html = [string]$link.Html
        $downloadUrl = [string]$link.Url
        $sourceFileName = [string]$link.SourceFileName
        $browserPageHash = [string]$link.PageHash
        $session = $link.Session
    }

    $pageHash = Get-WinstPageHashFromPage -Item $item -Html $html -Url $downloadUrl -PageUrl $pageUrl -Result $result `
        -BrowserPageHash $browserPageHash -SourceFileName $sourceFileName
    if ($result.Error) { return $result }

    $versionResult = Resolve-WinstPageVersion -Source $source -Html $html -DownloadUrl $downloadUrl `
        -VersionFrom $versionFrom -PageUrl $pageUrl -Context $Context
    if ($versionResult.Error) { $result.Error = $versionResult.Error; return $result }
    $result.Version = [string]$versionResult.Version

    $filesResult = New-WinstPageResolvedFiles -Context $Context -Source $source -Item $item -Declared $declared `
        -DownloadUrl $downloadUrl -Version $result.Version -PageHash $pageHash -Result $result -SourceFileName $sourceFileName
    if ($filesResult.Error) { $result.Error = $filesResult.Error; return $result }

    $result.Files = @($filesResult.Files)
    if ($null -ne $spec.ClickSpec -or $null -ne $spec.ThenClickSpec) {
        $result.Files[0]['urlFromClick'] = $true
    }
    if ($session -and (-not $sourceFileName -or $result.Files.Count -gt 1)) {
        $result.Headers = @(foreach ($file in $result.Files) {
            if ($file['thenPasteUrl']) { @{}; continue }
            $url = [string]$file['url']
            Get-WinstBrowserFileHeaders -Session $session -Url $url
            $request = $session.RequestHeaders[$url]
            if ($request -and $null -ne $request['Size']) { $file['size'] = $request['Size'] }
        })
    }
    $result.Ok = $true
    return $result
}
