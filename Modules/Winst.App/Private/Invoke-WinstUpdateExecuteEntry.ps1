#Requires -Version 5.1

function Invoke-WinstUpdateExecuteEntry {
    <#
    .SYNOPSIS
        更新准备：保护规则（不自动降级 / external 只报告）→ 按检查选定的来源复用安装流程。
    #>
    param([hashtable]$Context, $Row, $Ledger, $Snap, $EntryResult, [string]$InstalledVersion,
        [string]$DisplayName, [switch]$DownloadOnly, [switch]$Force, [switch]$Yes,
        [switch]$FilesOnly, [switch]$ForceSystemItems)

    $latest = [string]$Snap.Latest
    $latestSource = [string]$Snap.LatestSource
    $comparable = [bool]$Snap.Comparable
    $cmp = [int]$Snap.Cmp

    # —— 执行更新：保护规则 ——
    # 无法比较版本的两种按软件源里的定义安装：它们本来就没有「降级」这回事（没有可比对的版本），
    # 只需放行安装侧的「已装检查」（等同 --force，只作用于这一条）；「本机版本比软件源里新」的保护不变。
    $notice = ''
    $forceThisItem = [bool]$Force
    if (-not $comparable -or -not $latest) {
        if ($Snap.VersionFromPackage) {
            # 「版本号取自主包文件信息」的条目交给安装流程「先取包、再决定」——不强制重装
            $notice = '无法比较版本（版本号取自主包文件信息），取包后核对。'
        } else {
            $forceThisItem = $true
            $reasonText = '本机版本未知'
            if (-not $latest) { $reasonText = '软件源里没有可用的版本信息' }
            $notice = '无法比较版本（{0}），使用软件源里的定义。' -f $reasonText
        }
    }
    if ($comparable -and $latest -and $cmp -eq 0 -and -not $Force) {
        # 版本相同、只有配套文件有变化 → 走「仅配套文件更新」
        # 注意：-Force 时这一段整体被上面的条件短路掉 —— 用户明确要求重装，就不该走「只更新附加文件」
        $companionInfo = Get-WinstCompanionUpdateInfo -Context $Context -Plan $Row['Sources'][0]['Plan']
        if ($companionInfo.Error) { throw ('附加文件检查失败：{0}' -f $companionInfo.Error) }
        if ($Snap.VersionFromPackage -and $companionInfo.PrimaryCacheError -and -not $DownloadOnly) {
            $EntryResult.Network = [bool]$companionInfo.PrimaryCacheNetwork
            $EntryResult.Action = 'failed'
            Write-Host ('  {0}: {1}' -f $DisplayName, $companionInfo.PrimaryCacheError) -ForegroundColor Red
            return
        }
        if ($companionInfo.CompanionsOnly) {
            $notice = '附加文件待更新（{0} 个）: {1}' -f $companionInfo.ChangedCount, ($companionInfo.Names -join '、')
        }
        if (-not ($companionInfo.CompanionsOnly -or $companionInfo.PrimaryCacheError)) {
            $EntryResult.Action = 'latest'
            Write-Host ''
            Write-Host ('  {0}: 已是最新版本（{1}）。' -f $DisplayName, $InstalledVersion) -ForegroundColor Gray
            return
        }
    }
    if ($comparable -and $latest -and $cmp -lt 0 -and -not $Force) {
        $EntryResult.Action = 'newer'
        Write-Host ''
        if (Test-WinstMenuMode) {
            # 菜单里不能出现命令行开关：指向菜单里能做到重装 / 降级的入口
            Write-Host ('  {0}: 本机已安装 {1}，比软件源里的 {2} 更新；不自动降级（需要重装 / 降级请到「安装软件」里搜索「{0}」，按提示确认强制重装）。' -f $DisplayName, $InstalledVersion, $latest) -ForegroundColor DarkYellow
        } else {
            Write-Host ('  {0}: 本机已安装 {1}，比软件源里的 {2} 更新；如需降级请加 --force。' -f $DisplayName, $InstalledVersion, $latest) -ForegroundColor DarkYellow
        }
        return
    }

    # external 的免安装版 / 单文件程序：只报告，不覆盖
    $managed = Get-EntryString -Entry $Ledger -Key 'managed'
    if (-not $managed) { $managed = 'winst' }
    $type = (Get-EntryString -Entry $Ledger -Key 'type').Trim().ToLowerInvariant()
    if ($managed -ne 'winst' -and $type -and $type -ne 'installer') {
        $EntryResult.Action = 'external'
        Write-Host ''
        Write-Host ('  {0}: 当前 {1}  →  新版本 {2}（来自 {3}）  ↑' -f $DisplayName, $InstalledVersion, $latest, $latestSource) -ForegroundColor DarkYellow
        Write-Host '    该软件不是 winst 安装的，winst 不覆盖它，请用软件自己的方式更新。' -ForegroundColor DarkGray
        return
    }

    if ($notice -and -not $Yes) { Write-Host ('  {0}: {1}' -f $DisplayName, $notice) -ForegroundColor DarkYellow }
    $EntryResult.Target = New-WinstInstallTarget -Context $Context -Row $Row -Force:$forceThisItem -DownloadOnly:$DownloadOnly `
        -Yes:$Yes -FilesOnly:$FilesOnly -ForceSystemItems:$ForceSystemItems
    if ($Yes -and $notice) { $EntryResult.Target['Notice'] = $notice }
}
