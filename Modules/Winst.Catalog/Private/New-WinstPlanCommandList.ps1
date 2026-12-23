#Requires -Version 5.1

function New-WinstPlanCommandList {
    <#
    .SYNOPSIS
        按顺序展开 postInstall 和 uninstall.commands，出错时标注命令下标。
    #>
    param($Commands, [string]$Version, [string]$Field)

    $index = 0
    foreach ($item in @($Commands)) {
        New-WinstPlanCommand -Command $item -Version $Version -Field ('{0}[{1}]' -f $Field, $index)
        $index++
    }
}
