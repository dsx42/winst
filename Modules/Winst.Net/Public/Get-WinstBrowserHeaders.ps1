#Requires -Version 5.1

function Get-WinstBrowserHeaders {
    <#
    .SYNOPSIS
        返回页面抓取与文件探测用的请求头，优先保留取址时得到的会话头。
    .DESCRIPTION
        不声明 Accept-Encoding，避免 Windows PowerShell 5.1 拿到压缩字节。
    #>
    param([string]$Uri, [hashtable]$Headers)

    if ($Headers -and $Headers.Count) { return $Headers }
    return @{
        'User-Agent'      = Get-WinstBrowserUserAgent -Uri $Uri
        'Accept'          = 'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8,application/signed-exchange;v=b3;q=0.7'
        'Accept-Language' = 'zh-CN,zh;q=0.9'
        'Cache-Control'   = 'no-cache'
    }
}
