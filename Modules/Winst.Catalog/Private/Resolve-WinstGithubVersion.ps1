#Requires -Version 5.1

function Get-WinstReleaseText {
    param($Releases, [string]$Tag, [string]$Field)

    foreach ($item in @($Releases)) {
        if ([string]$item['Tag'] -ceq $Tag) { return [string]$item[$Field] }
    }
    return ''
}

function Resolve-WinstGithubVersion {
    <#
    .SYNOPSIS
        ② 版本来源：tag（默认）/ file（取自下载文件名）/ package（等取包）/ releaseTitle / releaseBody。
    .DESCRIPTION
        版本识别位置：默认 tag —— 发布 tag 就是版本；声明 file 表示
        「版本号不在 tag 里，而在下载文件名里」；声明 package 表示「发布元数据里没有版本号，等主包下载后从文件信息取」。
        releaseTitle / releaseBody 从发布元数据文本里按 versionBetween 截取（同一 release 打包多条产品线时用）。
    .OUTPUTS
        @{ Error; Version; ResultVersion; VersionFrom; VersionKind; VersionBetween }
    #>
    param([hashtable]$Context, $Source, [string]$Repo, [string]$ChosenTag, $Releases, [string]$Version)

    $result = @{ Error = ''; Version = ''; ResultVersion = ''; VersionFrom = ''; VersionKind = ''; VersionBetween = @() }
    $versionFrom = (Get-EntryString -Entry $Source -Key 'versionFrom').Trim().ToLowerInvariant()
    if (-not $versionFrom) { $versionFrom = 'tag' }
    $versionKind = (Get-EntryString -Entry $Source -Key 'versionKind').Trim()
    $versionBetween = @(Get-EntryArray -Entry $Source -Key 'versionBetween')

    if ($versionFrom -eq 'file' -and -not $versionKind -and $versionBetween.Count -eq 0) {
        $result.Error = '软件源里声明了 versionFrom: file（版本号取自下载文件名），但没有写怎么识别——请补上 versionKind 或 versionBetween'
        return $result
    }
    if ($versionFrom -in @('releaseTitle', 'releaseBody')) {
        if ($versionBetween.Count -eq 0) {
            $result.Error = ('软件源里声明了 versionFrom: {0}（版本号取自发布标题 / 正文），但没有写 versionBetween——请补上截取标记' -f $versionFrom)
            return $result
        }
        $field = if ($versionFrom -eq 'releaseTitle') { 'Title' } else { 'Body' }
        $kindText = if ($field -eq 'Title') { '标题' } else { '正文' }
        $metaSource = Get-WinstReleaseText -Releases $Releases -Tag $ChosenTag -Field $field
        if (-not $metaSource) {
            # $Releases 还没取过（releases/latest 路径不读列表）或列表里没有这条 tag → 现读一次发布列表
            try {
                $releases = @(Get-GitHubReleaseListTags -Context $Context -Repo $Repo)
                $metaSource = Get-WinstReleaseText -Releases $releases -Tag $ChosenTag -Field $field
            } catch {
                $result.Error = ('读取 {0} 的发布元数据失败：{1}' -f $Repo, $_.Exception.Message)
                return $result
            }
        }
        if (-not $metaSource) {
            $result.Error = ('{0} 的发布{1}读取失败（tag {2}），无法按 {3} 识别版本' -f $Repo, $kindText, $ChosenTag, $versionFrom)
            return $result
        }
        $metaVersion = Get-WinstVersionFromText -Text $metaSource -Kind $versionKind -Between $versionBetween
        if (-not $metaVersion) {
            $metaPreview = $metaSource
            if ($metaPreview.Length -gt 120) { $metaPreview = $metaPreview.Substring(0, 120) + '…' }
            $result.Error = ('{0} 的发布{1}「{2}」里识别不出版本号——请核对 versionBetween / versionKind' -f $Repo, $kindText, $metaPreview)
            return $result
        }
        $Version = [string]$metaVersion   # 供逐文件的 {version} 展开与文件记账使用（与 tag 版本解耦）
    }

    $result.Version = $Version
    # 包内取版仍用标签版本展开占位符，最终版本留待取包后确认。
    if ($versionFrom -ne 'package') { $result.ResultVersion = $Version }
    $result.VersionFrom = $versionFrom
    $result.VersionKind = $versionKind
    $result.VersionBetween = $versionBetween
    return $result
}
