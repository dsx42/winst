#Requires -Version 5.1

function Get-WinstHttpFailureCause {
    param([Exception]$Exception)

    while ($Exception.InnerException -and $Exception -isnot [Net.WebException]) {
        $Exception = $Exception.InnerException
    }
    return $Exception
}

function Get-WinstPastedResponseError {
    # 预检与正式引导使用相同的响应身份检查，诊断不包含重定向地址和服务器返回的文件名。
    param($Response, [string]$PageUrl, [string]$LandingUrl, [string]$FileName)

    if ($Response.ResponseUri -eq [uri]$PageUrl -or $Response.ResponseUri -eq [uri]$LandingUrl -or
            $Response.ContentType -match '^(?:text/html|application/xhtml\+xml)\b') {
        return '服务器返回了验证页或 HTML 页面'
    }

    # 优先使用响应声明的文件名。无声明时只核对路径中明确的文件名，允许无扩展名的取件接口。
    $disposition = [string]$Response.Headers['Content-Disposition']
    $actual = ''
    if ($disposition -match '(?:^|;)\s*filename\*\s*=\s*"?UTF-8''[^'']*''([^";]+)') {
        $actual = [uri]::UnescapeDataString($Matches[1].Trim())
    } elseif ($disposition -match '(?:^|;)\s*filename\s*=\s*(?:"([^"]+)"|([^;]+))') {
        $actual = ([string]$Matches[1] + [string]$Matches[2]).Trim()
    } else {
        $leaf = Get-FileNameFromUrl -Url $Response.ResponseUri.AbsolutePath
        if ($leaf -match '\.[a-z0-9]+$' -and $leaf -notmatch '\.(?:php|aspx?|jsp|cgi|do|ashx)$') { $actual = $leaf }
    }
    if ($actual -and $actual -ine $FileName) { return ('响应文件名与所选文件 {0} 不符' -f $FileName) }
    return ''
}
