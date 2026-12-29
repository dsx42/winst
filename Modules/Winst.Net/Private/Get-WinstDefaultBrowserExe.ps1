#Requires -Version 5.1

function Get-WinstDefaultBrowserExe {
    <#
    .SYNOPSIS
        用当前用户的 HTTP / HTTPS 协议关联获取浏览器程序路径。
    #>
    param([ValidateSet('http','https')][string]$Scheme)

    if (-not ('WinstNative.Association' -as [type])) {
        Add-Type -Namespace WinstNative -Name Association -MemberDefinition @"
[System.Runtime.InteropServices.DllImport("shlwapi.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode, ExactSpelling = true)]
public static extern int AssocQueryStringW(uint flags, uint str, string assoc, string extra,
    System.Text.StringBuilder output, ref uint length);
"@ -ErrorAction Stop
    }

    # ASSOCF_IS_PROTOCOL + ASSOCSTR_EXECUTABLE。第一次查询返回 S_FALSE 和含终止符的长度。
    [uint32]$length = 0
    $hr = [WinstNative.Association]::AssocQueryStringW(0x1000, 2, $Scheme, 'open', $null, [ref]$length)
    if ($hr -ne 1 -or $length -le 1) { throw ('查询 {0} 协议关联失败（0x{1:X8}）' -f $Scheme, $hr) }
    $path = New-Object Text.StringBuilder([int]$length)
    $hr = [WinstNative.Association]::AssocQueryStringW(0x1000, 2, $Scheme, 'open', $path, [ref]$length)
    if ($hr -ne 0 -or -not $path.Length) { throw ('读取 {0} 默认浏览器路径失败（0x{1:X8}）' -f $Scheme, $hr) }
    return $path.ToString()
}
