#Requires -Version 5.1

function Get-WinstCachedHeadSize {
    <#
    .SYNOPSIS
        从当前文件已完成的 HEAD 探测读取总长度，按同一地址、会话请求头和代理匹配。
    #>
    param([hashtable]$Context, [string]$Uri, [hashtable]$Headers)

    if ($Uri -notmatch '^https?://') { return }
    $requestHeaders = Get-WinstBrowserHeaders -Uri $Uri -Headers $Headers
    $requestKey = Get-WinstHttpCacheKey -Uri $Uri -Headers $requestHeaders -Method 'Head'
    foreach ($proxy in @(Get-WinstProxyAttempts -Context $Context)) {
        $head = Invoke-WinstCachedHeadRequest -Uri $Uri -Headers $requestHeaders -Proxy $proxy -RequestKey $requestKey -CachedOnly
        if ($head -and $null -ne $head.Size) { return $head.Size }
    }
}
