#Requires -Version 5.1

function Show-WinstPlanDetail {
    <#
    .SYNOPSIS
        按已确认的操作展示下载或安装计划，路径按本机设置展开。
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Context,
        [Parameter(Mandatory = $true)]$Plan,
        [string]$SourceName,
        $StateRead, [switch]$IsUpgrade, [switch]$UseCacheVersion, [switch]$DownloadOnly,
        [array]$Dependencies, [string[]]$IgnoredOptions
    )

    if (-not $StateRead) { $StateRead = Read-WinstState -InstallRoot $Context.InstallRoot }
    $ledger = Get-WinstInstalledApp -State $StateRead.State -Id $Plan.id
    $shortcutDirs = @{}
    if (-not $DownloadOnly) { $shortcutDirs = Get-WinstPlanShortcutDirectories }

    $installedVersion = Get-EntryString -Entry $ledger -Key 'version'
    $installedDir = Get-EntryString -Entry $ledger -Key 'installDir'

    Show-ResolvedAppPlan -Plan $Plan -SourceName $SourceName -DownloadOnly:$DownloadOnly `
        -InstallRoot $Context.InstallRoot -PkgDir $Context.PkgDir `
        @shortcutDirs `
        -InstalledVersion $installedVersion -InstalledDir $installedDir -IsUpgrade:$IsUpgrade -UseCacheVersion:$UseCacheVersion -Context $Context -StateRead $StateRead

    if ((Get-EntryString $Plan 'type') -eq 'download') {
        Write-Host '    这是「仅下载软件包」类型的软件：只下载软件包到安装包位置，不安装到电脑。' -ForegroundColor DarkGray
        if ($IgnoredOptions.Count) {
            if (Test-WinstMenuMode) {
                Write-Host '    提示: 仅下载软件包的软件只有「下载软件包」这一步，安装类选项已忽略。' -ForegroundColor DarkYellow
            } else {
                Write-Host ('    提示: 仅下载软件包的软件不适用 {0}，已忽略。' -f ($IgnoredOptions -join ' / ')) -ForegroundColor DarkYellow
            }
        }
    }
    if ($Dependencies.Count) {
        $parts = foreach ($step in $Dependencies) { '{0}（{1}）' -f $step.Name, $step.ActionText }
        Write-Host ('    依赖: 将一并处理 {0}' -f ($parts -join '、')) -ForegroundColor DarkYellow
    }
}
