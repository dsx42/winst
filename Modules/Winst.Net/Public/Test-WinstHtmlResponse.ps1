#Requires -Version 5.1

function Test-WinstHtmlResponse {
    <#
    .SYNOPSIS
        通过响应开头识别 HTML 或验证页，供手贴直链预检和下载后检查共用。
    #>
    param([string]$Prefix)

    return $Prefix -match '(?s)^\uFEFF?\s*(?:(?:<!--.*?-->|<\?xml.*?\?>)\s*)*<(?:!doctype\s+html|html|head|body|title|script|form|meta)\b' -or
        (Test-WinstBotChallengePage -Html $Prefix)
}
