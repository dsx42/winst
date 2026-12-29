#Requires -Version 5.1

function Invoke-WinstUpdateTargets {
    <#
    .SYNOPSIS
        检查 / 执行更新：解析目标集合 → 取软件源最新版本 → 比较 → 复用安装流程更新。
    .DESCRIPTION
        - 未指定 id：遍历安装记录里的全部软件；指定 id：只处理这些软件（未安装项报告并跳过）。
        - `-Check` 仅报告。
        - `-DownloadOnly` 只刷新软件包缓存，不安装。
        - `-FilesOnly` 仅更新文件：环境变量 / PATH 保持原样，快捷方式只修正已存在的、不新建，
          避免更新同族软件时改写 `JAVA_HOME` 之类的共享变量。
          不带该开关时按「设置 → 更新方式」——默认档「只更新文件」对更新采用同一规则，
          CLI 与菜单两条入口在更新场景下行为一致，差别只在首次安装时是否补齐（`--files-only` 不补）。
        - `-ForceSystemItems` 完整更新：按软件源里的定义覆盖已存在的环境变量 / 快捷方式，忽略「设置 → 更新方式」。
        - `-SourceName` 明确指定用哪个软件源更新（CLI `--source` / 「自定义更新」）；
          缺省优先**安装时选择的那个来源**（安装记录 `manifestOrigin`），它不可用、或它没有比本机更新的版本
          而别的来源有 → 回退到「有更新版本」的来源并说明；都没命中才按默认优先级
          （本地清单 → 内置源 → 其它按添加顺序）。
        - `-BatchUpdate` 表示「一批更新」（`update --all` / 菜单「全部更新」/ 已下载包与软件列表的批量更新）：
          与单独更新一条同一套判定，差别只在 package 来源的「取包前」判定——批量更新不预先下载拿不准的包。
        - external 记录规则：installer 类可更新（成功后转为 winst 管理）；
          免安装版 / 单文件程序一律只报告、不覆盖。
        单条软件的判定与执行见 Invoke-WinstUpdateEntry；汇总与退出码见 Write-WinstUpdateExitCode。
    .OUTPUTS
        @{ Ok; ExitCode; Updatable; Updated; Skipped; Failed; UpToDate; NotInstalled; Unknown;
           Reported; Network }。菜单以 -Quiet 检查时另含逐项结果 Entries。
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Context,
        [string[]]$Ids = @(),
        [switch]$Check,
        [switch]$DownloadOnly,
        [switch]$Force,
        [switch]$Yes,
        [switch]$Quiet,
        [switch]$NoRefresh,
        [switch]$FilesOnly,
        [switch]$ForceSystemItems,
        [switch]$BatchUpdate,
        [string]$SourceName,
        $Choices
    )

    $result = @{
        Ok = $false; ExitCode = 0; Updatable = 0; Updated = 0; Skipped = 0; Failed = 0;
        UpToDate = 0; NotInstalled = 0; Unknown = 0; Reported = 0; Network = $false;
        RefreshFailed = 0; InternalFailed = 0
    }

    if ($Quiet) { $result.Entries = New-Object 'System.Collections.ArrayList' }

    # 0. 读台账 / 目标集合 / 按需刷新 / 搜索目录
    $targets = Resolve-WinstUpdateTargets -Context $Context -Ids $Ids -Quiet:$Quiet -NoRefresh:$NoRefresh -Result $result
    if ($targets.Empty) {
        # 读台账失败时 ExitCode 已被置 1（Ok 保持 false）；正常「没有已安装软件」则视为成功
        if ([int]$result.ExitCode -eq 0) { $result.Ok = $true }
        return $result
    }
    $state = $targets.State
    $installedTargets = 0
    $downloadOnlySkipped = 0   # 指定 id 里「仅下载」类型的条数（结尾提示据此改口径）

    $entries = @()
    $pending = @()
    $defaults = @{
        Force = $Force; Yes = $Yes; FilesOnly = $FilesOnly; ForceSystemItems = $ForceSystemItems; SourceName = $SourceName
    }
    $sourceLookup = @{}
    $counterByAction = @{
        check = 'Updatable'; files = 'Updatable'; latest = 'UpToDate'; newer = 'Unknown'; unknown = 'Unknown'
        updated = 'Updated'; skipped = 'Skipped'; cancelled = 'Skipped'; external = 'Reported'; failed = 'Failed'
    }
    $allTargets = @($targets.Explicit).Count -eq 0
    $batchUpdate = $BatchUpdate -or $allTargets
    foreach ($id in @($targets.TargetIds)) {
        try {
            $ledger = Get-WinstInstalledApp -State $state -Id $id
            if (-not $ledger) {
                if (Write-WinstUpdateMissingEntry -Id $id -RowById $targets.RowById -SourceName $SourceName) { $downloadOnlySkipped++ }
                $result.NotInstalled++
                continue
            }
            $installedTargets++
            $settings = $defaults
            if ($Choices) { $settings = $Choices[$id] }
            $one = Invoke-WinstUpdateEntry -SourceLookup $sourceLookup -Context $Context -Id $id -Ledger $ledger -RowById $targets.RowById `
                -Check:$Check -DownloadOnly:$DownloadOnly -Quiet:$Quiet -BatchUpdate:$batchUpdate @settings
            if ($one.Target) { $pending += $one.Target }
        } catch [System.Management.Automation.PipelineStoppedException] { throw
        } catch {
            $result.InternalFailed++
            $one = New-WinstUpdateEntryResult -Id $id -Name $id
            $one.Network = Test-WinstNetworkException -Exception $_.Exception
            $one.Action = 'failed'
            $one.Message = $_.Exception.Message
            if (-not $Quiet) { Write-Host ('  {0}: 处理失败 —— {1}' -f $id, $one.Message) -ForegroundColor Red }
        }
        $entries += $one
    }

    if ($pending.Count) { Invoke-WinstInstallBatch -Context $Context -Targets $pending }
    foreach ($one in $entries) {
        if ($one.Target) { Complete-WinstUpdateEntry -EntryResult $one }
        if ($one.Network) { $result.Network = $true }
        if ($Quiet) { [void]$result.Entries.Add($one) }
        $result[$counterByAction[$one.Action]]++
    }

    return (Write-WinstUpdateExitCode -Result $result -Check:$Check -Quiet:$Quiet `
            -Explicit (@($targets.Explicit)) -InstalledTargets $installedTargets -DownloadOnlySkipped $downloadOnlySkipped)
}
