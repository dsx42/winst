#Requires -Version 5.1

function New-WinstPlanCommand {
    <#
    .SYNOPSIS
        展开清单命令的版本占位符并生成解析锁中的公共命令字段。
    #>
    param($Command, [string]$Version, [string]$Field)

    $exe = Expand-VersionPlaceholder -Text (Get-EntryString -Entry $Command -Key 'exe') -Version $Version
    if ([string]::IsNullOrWhiteSpace($exe)) { throw ($Field + '.exe 不能为空') }
    $block = [ordered]@{
        exe        = $exe
        args       = Expand-VersionPlaceholder -Text (Get-EntryString -Entry $Command -Key 'args') -Version $Version
        timeoutSec = (Get-EntryInt -Entry $Command -Key 'timeoutSec' -Default 600)
    }
    if (Get-EntryBool -Entry $Command -Key 'requireAdmin') { $block['requireAdmin'] = $true }
    return $block
}
