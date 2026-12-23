#Requires -Version 5.1

function Copy-WinstManifestCommand {
    <#
    .SYNOPSIS
        校验清单命令的公共字段，允许调用方为查询和恢复命令指定额外字段。
    #>
    param($Value, [string]$Label, [string[]]$ExtraFields = @(), [string[]]$ExtraStrings = @())

    $strings = @('exe', 'args') + $ExtraStrings
    $fields = $strings + @('timeoutSec', 'requireAdmin') + $ExtraFields
    $command = Copy-WinstManifestFields -Value $Value -Label $Label -Fields $fields -Strings $strings -Booleans @('requireAdmin')
    if ($command.Contains('timeoutSec')) {
        $seconds = 0
        if (-not [int]::TryParse([string]$command['timeoutSec'], [ref]$seconds) -or $seconds -le 0) {
            throw ($Label + '.timeoutSec 必须是正整数')
        }
    }
    return $command
}
