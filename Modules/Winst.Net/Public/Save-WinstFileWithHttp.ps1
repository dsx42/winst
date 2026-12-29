#Requires -Version 5.1

function Save-WinstFileWithHttp {
    <#
    .SYNOPSIS
        下载引擎首次引导时，经指定连接将文件直接下载到本次暂存位置。
    #>
    param([uri]$Uri, [string]$OutFile, [hashtable]$Headers, [string]$ProxyUrl, [scriptblock]$OnProgress, $PastedFile)

    $response = $null
    $file = $null
    $received = 0L
    $kind = 'Other'
    try {
        # PowerShell 5.1 的 IWR -OutFile 遇到响应提前结束也可能成功，需要核对同一响应的长度。
        $request = [Net.WebRequest]::Create($Uri)
        $request.Timeout = 900000
        if ($ProxyUrl) { $request.Proxy = New-Object Net.WebProxy($ProxyUrl) }
        if ($Headers['Referer']) { $request.Referer = $Headers['Referer'] }
        if ($Headers['User-Agent']) { $request.UserAgent = $Headers['User-Agent'] }
        if ($Headers['Cookie']) {
            $request.CookieContainer = New-Object Net.CookieContainer
            foreach ($pair in ($Headers['Cookie'] -split ';\s*')) {
                $parts = $pair -split '=', 2
                if ($parts.Count -ne 2) { throw '下载请求的 Cookie 格式无效' }
                $cookie = New-Object Net.Cookie($parts[0].Trim(), $parts[1], '/')
                $request.CookieContainer.Add($Uri, $cookie)
            }
        }
        $response = $request.GetResponse()
        if ($PastedFile) {
            # 引导下载发出的是完整 GET，不能将分段响应当作完整安装包。
            if ([int]$response.StatusCode -ne 200 -or $response.Headers['Content-Range']) {
                return @{ Ok = $false; FailureKind = 'Input'; Error = '完整文件请求收到无效的分段响应' }
            }
            $problem = Get-WinstPastedResponseError -Response $response -PageUrl $PastedFile.pageUrl `
                -LandingUrl $PastedFile.url -FileName $PastedFile.sourceFileName
            if ($problem) { return @{ Ok = $false; FailureKind = 'Input'; Error = $problem } }
        }
        $stream = $response.GetResponseStream()
        $kind = 'Disk'
        $file = [IO.File]::Open($OutFile, 'Create', 'Write', 'None')
        $buffer = New-Object byte[] 65536
        $total = $null
        if ($response.ContentLength -gt 0) { $total = $response.ContentLength }
        if ($OnProgress) {
            try { $null = & $OnProgress $received $total $null } catch { $OnProgress = $null }
            $clock = [Diagnostics.Stopwatch]::StartNew()
        }
        while ($true) {
            $kind = 'Other'
            if ($received -gt 0) { $kind = 'Interrupted' }
            $count = $stream.Read($buffer, 0, $buffer.Length)
            if ($count -gt 0) {
                $kind = 'Disk'
                $file.Write($buffer, 0, $count)
                $received += $count
            }
            # 每次写入都累计，只在刷新或流结束时跨模块调用。
            if ($OnProgress -and ($count -eq 0 -or $clock.ElapsedMilliseconds -ge 500)) {
                try { $null = & $OnProgress $received $total $null } catch { $OnProgress = $null }
                $clock.Restart()
            }
            if ($count -eq 0) { break }
        }
        if ($response.ContentLength -ge 0 -and $received -ne $response.ContentLength) {
            throw ('响应提前结束，收到 {0} 字节，预期 {1} 字节' -f $received, $response.ContentLength)
        }
        $kind = 'Disk'
        $file.Close()
        return @{ Ok = $true }
    } catch {
        $statusCode = 0
        $cause = Get-WinstHttpFailureCause -Exception $_.Exception
        if ($cause -is [Net.WebException]) {
            if ($cause.Response -is [Net.HttpWebResponse]) {
                $kind = 'Http'
                $statusCode = [int]$cause.Response.StatusCode
            }
            elseif ($cause.Status -in @('NameResolutionFailure', 'ProxyNameResolutionFailure', 'ConnectFailure', 'Timeout') -and $received -eq 0) { $kind = 'Connect' }
            if ($cause.Response) { $cause.Response.Close() }
        }
        return @{ Ok = $false; FailureKind = $kind; StatusCode = $statusCode; Error = $_.Exception.Message }
    } finally {
        if ($file) { $file.Dispose() }
        if ($response) { $response.Close() }
    }
}
