#Requires -Version 5.1

function New-WinstRestoreOnUpdateBlock {
    <#
    .SYNOPSIS
        生成更新恢复规则，解析锁只保存命令与策略，查询结果由安装流程单独管理。
    #>
    param($Restore, [string]$Version)

    $block = [ordered]@{}
    foreach ($key in @('list', 'install')) {
        $field = 'restoreOnUpdate.' + $key
        $command = New-WinstPlanCommand -Command $Restore[$key] -Version $Version -Field $field
        if (-not (Test-WinstArgumentSafe -Value $command.exe)) { throw ($field + '.exe 含有双引号或控制字符') }
        if (-not (Test-WinstArgumentTemplateSafe -Value $command.args)) { throw ($field + '.args 含有控制字符或未闭合的双引号') }
        if ($command.timeoutSec -gt 2147483) { throw ($field + '.timeoutSec 超出进程等待时间范围') }
        $block[$key] = $command
    }

    $list = $Restore['list']
    foreach ($key in @('jsonPath', 'where', 'itemPath')) {
        if ($list.Contains($key)) { $block.list[$key] = $list[$key] }
    }

    $install = $Restore['install']
    $mode = (Get-EntryValue -Entry $install -Key 'type' -Default 'missing').Trim().ToLowerInvariant()
    if ($mode -notin @('missing', 'all')) { throw 'restoreOnUpdate.install.type 只支持 missing / all' }
    $policy = (Get-EntryValue -Entry $install -Key 'version' -Default 'last').Trim().ToLowerInvariant()
    if ($policy -notin @('last', 'original')) { throw 'restoreOnUpdate.install.version 只支持 last / original' }

    $append = Get-EntryValue -Entry $install -Key 'append'
    $suffix = Get-EntryString -Entry $append -Key 'lastSuffix'
    $separator = Get-EntryString -Entry $append -Key 'versionSeparator'
    if ($policy -eq 'original' -and -not $separator.Trim()) {
        throw 'restoreOnUpdate.install.version 为 original 时必须填写 restoreOnUpdate.install.append.versionSeparator'
    }
    if (-not (Test-WinstArgumentSafe -Value $suffix) -or -not (Test-WinstArgumentSafe -Value $separator)) {
        throw 'restoreOnUpdate.install.append 的后缀和分隔符不能含有双引号或控制字符'
    }

    $block.install['type'] = $mode
    $block.install['version'] = $policy
    $block.install['append'] = [ordered]@{
        lastSuffix       = $suffix
        versionSeparator = $separator
        batch            = Get-EntryBool -Entry $append -Key 'batch'
    }
    return $block
}
