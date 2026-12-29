#Requires -Version 5.1

function Get-WinstPageDownloadHeaders {
    <#
    .SYNOPSIS
        返回本次取址时保存的文件请求头。需要浏览器而会话凭据缺失时返回空值，供下载方重新取址。
    #>
    param([hashtable]$Context, $Plan, [string]$SourceName, [string]$Id, [int]$Index, [string]$Url)

    $download = Get-EntryValue $Plan 'download'
    if ((Get-EntryString $download 'kind') -ne 'page') { return @{} }
    if ($Index -eq 0) {
        $files = @(Get-EntryArray $download 'files')
        if ($files.Count -and (Get-EntryBool $files[0] 'thenPasteUrl')) { return @{} }
    }
    $browser = Get-EntryValue $download 'browser'
    if ($null -ne $browser -and -not $browser) { return @{} }

    return Get-WinstPageSessionHeaders -Context $Context -SourceName $SourceName -Id $Id -Index $Index -Url $Url
}