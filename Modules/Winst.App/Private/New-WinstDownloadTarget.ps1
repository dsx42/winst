#Requires -Version 5.1

function New-WinstDownloadTarget {
    <#
    .SYNOPSIS
        下载更新包与制作套件按各自已选定的条目收包，不触发安装、重装确认或额外展开依赖。
    #>
    param($Entry, [switch]$RequireCurrent, [string]$Title)

    return @{
        Parameters = @{
            Plan = $Entry['Plan']; SourceName = [string]$Entry['Source']; DownloadOnly = $true
            RequireCurrent = $RequireCurrent
        }
        Title = $Title
        Dependencies = @(); AskReinstall = $false
        Result = $null
    }
}
