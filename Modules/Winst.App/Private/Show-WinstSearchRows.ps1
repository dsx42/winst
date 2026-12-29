#Requires -Version 5.1

function Test-WinstGroupedItems {
    param($Items)

    foreach ($item in $Items) {
        if ([string]$item['Group']) { return $true }
    }
    return $false
}

function Write-WinstSearchRows {
    # 菜单和命令行共用搜索行，返回仅下载的软件数供命令行汇总。
    param($Rows, [hashtable]$Context, [hashtable]$State)

    $index = 0
    $downloadTypeCount = 0
    $hasGrouped = Test-WinstGroupedItems -Items $Rows
    $cacheIndex = (Read-WinstCacheIndex -PkgDir $Context.PkgDir).Index
    $lastGroup = ''
    foreach ($row in $Rows) {
        $index++
        $lastGroup = Write-WinstGroupHeading -Group ([string]$row['Group']) -LastGroup $lastGroup -ShowUngrouped:$hasGrouped
        $view = Get-WinstSearchRowView -Row $row -State $State -Context $Context -CacheIndex $cacheIndex
        Write-WinstSearchRow -Item $view -Number $index
        if ($view.Type -eq 'download') { $downloadTypeCount++ }
    }
    return $downloadTypeCount
}

function Show-WinstSearchRows {
    <#
    .SYNOPSIS
        展示搜索结果（每行一个 id，列出各软件源与版本、是否已安装）；**不分页**，一次全部列出。
    .DESCRIPTION
        列表规模 = 一次搜索的命中数，分页只会让人多点几次 n / p 才看到全貌，因此直接列完；
        统计信息（共多少个）在列表顶部与底部各给一份，滚到列表末尾也能看到规模。
    .OUTPUTS
        [int[]] 用户选择的编号（未选择返回空数组）
    #>
    param(
        $Rows,
        [hashtable]$State, [hashtable]$Context
    )

    $rows = @($Rows)

    Write-Host ''
    $summaryText = ('共 {0} 个软件' -f $rows.Count)
    Write-Host ('  {0}' -f $summaryText) -ForegroundColor DarkGray
    $null = Write-WinstSearchRows -Rows $rows -Context $Context -State $State

    # 底部再给一份统计（与顶部同一句），滚到列表末尾不用翻回顶部
    Write-Host ('  {0}' -f $summaryText) -ForegroundColor DarkGray
    Write-Host '  输入编号选择（可多选，如 1 3 5）；回车 = 取消' -ForegroundColor DarkGray

    $selection = Read-WinstIndexSelection -Prompt '  请选择' -Count $rows.Count -AllowMultiple
    if ($selection.Action -eq 'quit') { Set-WinstQuit; return @() }
    return @($selection.Indexes | ForEach-Object { [int]$_ + 1 })
}
