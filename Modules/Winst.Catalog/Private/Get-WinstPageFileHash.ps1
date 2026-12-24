#Requires -Version 5.1

function Get-WinstPageFileHash {
    <#
    .SYNOPSIS
        从文件名所在页面条目提取摘要，归属不明确时由调用方报错。
    #>
    param([string]$Html, [string]$Url, [string]$SourceFileName)

    $paste = [bool]$SourceFileName
    if ($paste) {
        # 锚点可能只显示“下载”。把路径或无键名查询串里的目标还原成完整文件名字段。
        $uri = [Uri]$Url
        if ($uri.Query -and [Uri]::UnescapeDataString($uri.Query.Substring(1)) -ceq $SourceFileName) {
            $Html = $Html.Replace($uri.Query, '/' + $SourceFileName).Replace('?' + $SourceFileName, '/' + $SourceFileName)
        } elseif ($uri.Segments[-1].Contains('%')) {
            $Html = $Html.Replace('/' + $uri.Segments[-1], '/' + $SourceFileName)
        }
    } else {
        $SourceFileName = Get-FileNameFromUrl -Url $Url
    }
    $found = Get-WinstAdjacentFileHash -Text $Html -FileName $SourceFileName -PreferSha256:$paste
    if ($found.Ok) { return [string]$found.Hash }
    return ''
}
