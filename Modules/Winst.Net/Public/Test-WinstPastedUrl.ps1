#Requires -Version 5.1

function Test-WinstPastedUrl {
    <#
    .SYNOPSIS
        只读文件开头验证临时直链。不经 HTTP 缓存，诊断不含请求地址或响应正文。
    #>
    param([string]$Url, [string]$PageUrl, [string]$LandingUrl, [string]$FileName, [string]$ProxyUrl, [string]$UserAgent)

    try { Assert-WinstHttpUrl -Url $Url }
    catch { return @{ Ok = $false; FailureKind = 'Input'; Error = '请提供完整的 HTTP(S) 下载直链' } }
    if (-not (Test-WinstArgumentSafe $Url) -or $Url -match '[\p{Cc}\s\\]|%(?![0-9a-f]{2})') {
        return @{ Ok = $false; FailureKind = 'Input'; Error = '下载地址含有非法字符或无效的百分号编码' }
    }
    $uri = [uri]$Url
    if ($uri -eq [uri]$PageUrl -or $uri -eq [uri]$LandingUrl) {
        return @{ Ok = $false; FailureKind = 'Input'; Error = '这是列表页或中转页，请复制下载按钮的链接' }
    }

    $response = $null
    $request = $null
    $read = 0
    try {
        $request = [Net.HttpWebRequest]::Create($uri)
        $request.Timeout = 15000
        $request.ReadWriteTimeout = 5000
        $request.KeepAlive = $false
        if (-not $UserAgent) { $UserAgent = Get-WinstBrowserUserAgent -Uri $LandingUrl }
        $request.UserAgent = $UserAgent
        if ($ProxyUrl) { $request.Proxy = New-Object Net.WebProxy($ProxyUrl) }
        $limit = 4096
        $request.AddRange(0, $limit - 1)
        $response = $request.GetResponse()
        $status = [int]$response.StatusCode
        $range = [string]$response.Headers['Content-Range']
        $size = Get-WinstResponseFileSize -StatusCode $status -ContentLength $response.ContentLength -ContentRange $range
        if ($status -eq 206) {
            # 首段可以短于请求范围。总长为 * 时保留未知，绝不拿分段长度作为整包大小。
            if ($range.Trim() -notmatch '^bytes 0-([0-9]{1,4})/([0-9]+|\*)$' -or
                    [int]$Matches[1] -ge $limit -or ($Matches[2] -ne '*' -and $null -eq $size) -or
                    ($response.ContentLength -ge 0 -and $response.ContentLength -ne (1 + [int]$Matches[1]))) {
                return @{ Ok = $false; FailureKind = 'Input'; Error = '服务器返回的 Content-Range 与请求范围或响应长度不符' }
            }
            $limit = 1 + [int]$Matches[1]
        } elseif ($status -ne 200 -or $range) {
            return @{ Ok = $false; FailureKind = 'Input'; Error = ('服务器未返回有效的文件响应（HTTP {0}）' -f $status) }
        }

        $buffer = New-Object byte[] $limit
        $stream = $response.GetResponseStream()
        $clock = [Diagnostics.Stopwatch]::StartNew()
        while ($read -lt $limit) {
            $left = 5000 - $clock.ElapsedMilliseconds
            if ($left -le 0) { throw '读取下载链接响应超时' }
            if ($stream.CanTimeout) { $stream.ReadTimeout = $left }
            $count = $stream.Read($buffer, $read, $limit - $read)
            if (-not $count) { break }
            $read += $count
        }
        if ($read -eq 0) { return @{ Ok = $false; FailureKind = 'Input'; Error = '下载链接返回空文件' } }
        if ($read -lt $limit -and ($status -eq 206 -or $response.ContentLength -gt $read)) {
            return @{ Ok = $false; FailureKind = 'Interrupted'; Error = '读取下载链接时连接中断，响应不完整' }
        }
        $prefix = [Text.Encoding]::UTF8.GetString($buffer, 0, $read)
        $problem = Get-WinstPastedResponseError -Response $response -PageUrl $PageUrl -LandingUrl $LandingUrl -FileName $FileName
        if ($problem) { return @{ Ok = $false; FailureKind = 'Input'; Error = $problem } }
        if (Test-WinstHtmlResponse -Prefix $prefix) {
            return @{ Ok = $false; FailureKind = 'Input'; Error = '服务器返回了验证页或 HTML 页面' }
        }
        return @{ Ok = $true; Size = $size }
    } catch [Management.Automation.PipelineStoppedException] { throw }
    catch {
        $cause = Get-WinstHttpFailureCause -Exception $_.Exception
        if ($cause -is [Net.WebException] -and $cause.Response -is [Net.HttpWebResponse]) {
            $response = $cause.Response
            $code = [int]$response.StatusCode
            return @{ Ok = $false; FailureKind = 'Http'; StatusCode = $code; Error = ('检查下载链接时服务器返回 HTTP {0}' -f $code) }
        }
        if ($read -gt 0) { return @{ Ok = $false; FailureKind = 'Interrupted'; Error = '读取下载链接时连接中断，响应不完整' } }
        return @{ Ok = $false; FailureKind = 'Connect'; Error = '无法检查下载链接，请检查网络连接和代理设置' }
    } finally {
        if ($request) { $request.Abort() }
        if ($response) { $response.Close() }
    }
}
