#Requires -Version 5.1

function Get-WinstPageSessionHeaders {
    <#
    .SYNOPSIS
        按软件、来源、文件顺序和地址取出本进程的浏览器会话头，供校验和下载共用。
    #>
    param([hashtable]$Context, [string]$SourceName, [string]$Id, [int]$Index, [string]$Url)

    $key = $Context.PkgDir, $SourceName, $Id -join [char]0
    $records = (Get-WinstState -Name WinstPageDownloadHeaders)[$key]
    if ($null -ne $records -and $Index -ge 0 -and $Index -lt $records.Count -and $records[$Index].Url -ceq $Url) {
        return $records[$Index].Headers
    }
    return $null
}
