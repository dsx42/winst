#Requires -Version 5.1

function Format-WinstRestorePolicy {
    <#
    .SYNOPSIS
        安装计划和执行结果共用的软件包恢复策略说明。
    #>
    param($Install)

    $scope = if ($Install.type -eq 'all') { '全部' } else { '仅缺失项' }
    $version = if ($Install.version -eq 'original') { '原版本' } else { '最新版' }
    $mode = if ($Install.append.batch) { '批量' } else { '逐项' }
    return ('{0}，{1}，{2}' -f $scope, $version, $mode)
}
