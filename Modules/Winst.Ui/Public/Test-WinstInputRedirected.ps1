#Requires -Version 5.1

function Test-WinstInputRedirected {
    <#
    .SYNOPSIS
        判断是否禁用了终端输入，或宿主已重定向标准输入。
    #>
    if (Get-EntryBool (Get-WinstState -Name WinstOptions) 'NoPrompt') { return $true }
    try {
        return [Console]::IsInputRedirected
    } catch {
        return $true
    }
}
