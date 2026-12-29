#Requires -Version 5.1

function Get-WinstBrowserUserAgent {
    <#
    .SYNOPSIS
        按协议关联或无头浏览器的实际路径生成 Windows 桌面 User-Agent，按进程缓存。
    #>
    param([uri]$Uri, [string]$BrowserExe)

    $key = $BrowserExe
    if (-not $key) { $key = $Uri.Scheme }
    $cache = Get-WinstState -Name WinstBrowserUserAgents
    if ($cache.ContainsKey($key)) { return $cache[$key] }

    try {
        if (-not $BrowserExe) { $BrowserExe = Get-WinstDefaultBrowserExe -Scheme $key }
        $name = Split-Path -Leaf $BrowserExe
        if ($name -notin @('chrome.exe', 'msedge.exe', 'firefox.exe')) { throw ('无法识别浏览器 {0}' -f $name) }
        $major = (Get-Item -LiteralPath $BrowserExe -ErrorAction Stop).VersionInfo.ProductMajorPart
        if ($major -le 0) { throw ('无法读取 {0} 的产品主版本' -f $name) }

        if ($name -eq 'firefox.exe') {
            $agent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:{0}.0) Gecko/20100101 Firefox/{0}.0' -f $major
        } else {
            $agent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/{0}.0.0.0 Safari/537.36' -f $major
            if ($name -eq 'msedge.exe') { $agent += ' Edg/{0}.0.0.0' -f $major }
        }
    } catch [Management.Automation.PipelineStoppedException] { throw }
    catch {
        $agent = 'winst/{0}' -f (Get-WinstProductVersion)
        Write-Warning ('{0}，User-Agent 使用 {1}。' -f $_.Exception.Message, $agent)
    }
    $cache[$key] = $agent
    return $agent
}
