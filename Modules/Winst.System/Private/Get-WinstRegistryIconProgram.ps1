#Requires -Version 5.1

function Get-WinstRegistryIconProgram {
    <#
    .SYNOPSIS
        从产品图标提取不带参数的本地 EXE，排除卸载器。旧版路径可已不存在。
    #>
    param($Entry)

    $icon = (Get-EntryString -Entry $Entry -Key 'DisplayIcon').Trim() -replace '\s*,\s*-?\d+$', ''
    $split = Split-WinstCommandLine -Text $icon
    if (-not $split.Ok -or $split.Args) { return '' }
    $path = [Environment]::ExpandEnvironmentVariables($split.Exe)
    if ($path -notmatch '^[a-z]:[\\/][^<>:"|?*\x00-\x1f]+\.exe$') { return '' }
    $path = [IO.Path]::GetFullPath($path)
    $name = [IO.Path]::GetFileName($path)
    if ($name -match '^(?:unins\d*|uninstall|msiexec|setup)\.exe$') { return '' }

    $uninstall = Split-WinstCommandLine -Text (Get-EntryString -Entry $Entry -Key 'UninstallString')
    if ($uninstall.Ok) {
        $exe = [Environment]::ExpandEnvironmentVariables($uninstall.Exe)
        if ($exe -ieq $name -or ($exe -match '^[a-z]:[\\/]' -and [IO.Path]::GetFullPath($exe) -ieq $path)) { return '' }
    }
    return $path
}
