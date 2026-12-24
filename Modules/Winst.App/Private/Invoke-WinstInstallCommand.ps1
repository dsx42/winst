#Requires -Version 5.1

function Invoke-WinstInstallCommand {
    <#
    .SYNOPSIS
        winst install / download <id>... 先展示计划，再按计划安装或下载。
        下载时优先使用 FluxDown 桌面程序，服务未接单时使用 FluxDown CLI。首次获取下载引擎时可由 winst 直接下载。
    .OUTPUTS
        [int] 退出码：0 成功 / 1 参数错误 / 2 网络失败 / 3 安装失败
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Context,
        [string[]]$Arguments,
        [switch]$DownloadOnly
    )

    $commandName = 'install'
    if ($DownloadOnly) { $commandName = 'download' }

    $ids = @()
    $force = $false
    $overwrite = $false
    $keep = @()
    $kill = $false
    $filesOnly = $false
    $forceSystemItems = $false
    $sourceName = ''
    $fromPath = ''
    $options = Get-WinstState -Name WinstOptions
    $yes = [bool]($options -and $options.Yes)

    for ($i = 0; $i -lt $Arguments.Count; $i++) {
        $text = $Arguments[$i]
        $option = ($text -split '=', 2)[0]
        if ($option -in @('--source','--from','--keep')) {
            $value = Read-WinstCliOptionValue -Tokens $Arguments -Index ([ref]$i)
            if (-not $value) {
                Write-Host ('  参数缺少取值：{0}' -f $option) -ForegroundColor Yellow
                return 1
            }
            if ($option -eq '--source') { $sourceName = $value }
            elseif ($option -eq '--from') { $fromPath = $value }
            else {
                $keep = @($value -split '[,，]' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
                if ($keep.Count -eq 0) { Write-Host '  --keep 必须指定至少一个保留路径。' -ForegroundColor Yellow; return 1 }
            }
            continue
        }
        if ($text -eq '--force') { $force = $true }
        elseif ($text -eq '--overwrite') { $overwrite = $true }
        elseif ($text -eq '--kill') { $kill = $true }
        elseif ($text -eq '--files-only') { $filesOnly = $true }
        elseif ($text -eq '--system-items') { $forceSystemItems = $true }
        elseif ($text.StartsWith('-')) {
            Write-Host ''
            Write-Host ('  未知参数: {0}' -f $text) -ForegroundColor Yellow
            return 1
        } else {
            $ids += $text
        }
    }

    # ---------------------------------------------------------------- 本地包
    # 从本地包（release zip 或已解压目录）安装 winst 自身。
    # 这里刻意短路掉下面全部流程：
    #
    #   - 不查软件源        全新机器还没有刷新过的源
    #   - 不解析依赖        解压一个 zip 不需要引擎
    #   - 不下载            包已经在磁盘上
    #
    # 这样就不会出现「装 winst 需要先能访问软件源」的自锁，
    # 而首次安装恰恰没有可访问的源。主要调用方是一行安装脚本 install.ps1。
    if ($fromPath) {
        if ($ids.Count -ne 1 -or ([string]$ids[0]).Trim() -ine 'winst') {
            Write-Host ''
            Write-Host '  --from 目前只支持安装 winst 自身：' -ForegroundColor Yellow
            Write-Host '    winst install winst --from <winst.zip 或解压后的目录>' -ForegroundColor Gray
            return 1
        }
        if ($DownloadOnly) {
            Write-Host ''
            Write-Host '  --from 是本地安装包，没有可下载的内容；请用 winst install。' -ForegroundColor Yellow
            return 1
        }

        # 本地自安装只接受适用的安装参数。
        $ignored = @()
        if ($overwrite) { $ignored += '--overwrite' }
        if (@($keep).Count -gt 0) { $ignored += '--keep' }
        if ($filesOnly) { $ignored += '--files-only' }
        if ($forceSystemItems) { $ignored += '--system-items' }
        if ($sourceName) { $ignored += '--source' }
        if ($kill) { $ignored += '--kill' }
        if ($ignored.Count -gt 0) {
            Write-Host ''
            Write-Host ('  本地自安装不适用 {0}。' -f ($ignored -join ' / ')) -ForegroundColor Yellow
            return 1
        }

        Write-Section ('{0} {1}' -f $commandName, 'winst')

        $selfResult = Install-WinstSelf -Context $Context -FromPath $fromPath -ForceUpdate:$force

        Write-Host ''
        if (-not $selfResult.Ok) {
            Write-Host ('  汇总: 成功 0 / 跳过 0 / 失败 1' ) -ForegroundColor Yellow
            Write-Host ('  {0}' -f $selfResult.Error) -ForegroundColor Red
            return 3
        }

        if ($selfResult.UpToDate) {
            Write-Host '  汇总: 成功 0 / 跳过 1 / 失败 0' -ForegroundColor Gray
        } else {
            Write-Host '  汇总: 成功 1 / 跳过 0 / 失败 0' -ForegroundColor Gray
        }
        return 0
    }

    if ($ids.Count -eq 0) {
        Write-Host ''
        Write-Host ('  用法: winst {0} <id> [<id>...]' -f $commandName) -ForegroundColor Yellow
        Write-Host ('  示例: winst {0} jdk21 Rufus' -f $commandName) -ForegroundColor Gray
        Write-Host '  可选参数: --force（相同版本也重装 / 降级）/ --overwrite / --keep a,b / --kill（结束正在运行的该软件）/ --yes' -ForegroundColor Gray
        Write-Host '            --files-only（环境变量 / PATH 保持原样，快捷方式只修正不新建；首次安装也不补系统项）' -ForegroundColor Gray
        Write-Host '            --system-items（完整更新：覆盖已存在的环境变量 / 快捷方式）' -ForegroundColor Gray
        Write-Host '            --source <名称>（只使用指定软件源）' -ForegroundColor Gray
        Write-Host '            --from <路径>（从本地 winst 安装包安装 winst 自身：zip 或解压目录；不走软件源、不联网）' -ForegroundColor Gray
        Write-Host '  说明: 软件源里是更新版本时直接按更新安装（无需 --force）；只有版本相同时才会跳过。' -ForegroundColor Gray
        Write-Host '  说明: 「仅下载软件包」类型的软件只下载到安装包位置（等同 winst download），不安装到电脑；--force / --overwrite / --keep 对它不适用。' -ForegroundColor Gray
        Write-Host '  说明: 软件声明了依赖（dependencies）时，会先把依赖里未安装 / 可更新的部分安装 / 更新，再装这个软件（统一确认一次）。' -ForegroundColor Gray
        return 1
    }

    $state = Read-WinstCommandState -Context $Context
    $refresh = Update-WinstDisplaySources -Context $Context -Ids $ids -Quiet
    Write-WinstRefreshErrors -Errors $refresh.Errors

    $okCount = 0
    $downloadOkCount = 0   # 仅下载类型：软件包下载成功（不写台账，汇总里单列）
    $skipCount = 0
    $failCount = 0
    $networkFailed = [bool]$refresh.Network
    $executionFailed = $false
    $parameterFailed = $false
    # 失败 / 跳过的原因：汇总只报条数，逐条原因在这里收好，结尾统一列出
    $failureNotes = @()
    $skipNotes = @()

    # id → 清单行 的索引一次建好：避免每个 id 都做一次全量子串扫描，
    # 也避免 N 个 id 各留一份全量缓存常驻。
    # 用 Ordinal（区分大小写）字典，与 id 精确匹配语义一致。
    $rowById = Get-WinstCatalogRowMap -Context $Context

    $sourceLookup = @{}
    foreach ($id in $ids) {
        try {
            Write-Section ('{0} {1}' -f $commandName, $id)

            $row = $null
            if ($rowById.Contains($id)) { $row = $rowById[$id] }
            if (-not $row) {
                Write-Host ('  软件源里没有找到「{0}」这个软件。' -f $id) -ForegroundColor Yellow
                $parameterFailed = $true
                $failCount++
                continue
            }

            # 指定 --source 时只使用指定的软件源。自动选源按「本地清单 → 内置源 → 其他源按添加顺序」排序。
            # 已安装的软件优先用有更新版本的来源。
            $installedVersion = ''
            $ledger = Get-WinstInstalledApp -State $state -Id $id
            if (-not $ledger) {
                # 循环里可能刚装过（如前面某个 id 的依赖就是它）：缓存台账里查不到时重读一次，
                # 否则会漏掉「本机已装」而按默认来源排序、把已装软件当成首次安装来提示
                $state = Read-WinstCommandState -Context $Context
                $ledger = Get-WinstInstalledApp -State $state -Id $id
            }
            if ($ledger) { $installedVersion = Get-EntryString -Entry $ledger -Key 'version' }
            $targetRow = Sort-WinstRowSources -Lookup $sourceLookup -Context $Context -Row $row -InstalledVersion $installedVersion
            if ($sourceName) {
                $selected = @($targetRow['Sources'] | Where-Object { [string]$_['Source'] -ieq $sourceName })
                if ($selected.Count -eq 0 -or -not $selected[0]['Ok'] -or -not $selected[0]['Plan']) {
                    $reason = '没有可用的安装计划'
                    if ($selected.Count -gt 0 -and [string]$selected[0]['Error']) { $reason = [string]$selected[0]['Error'] }
                    $failureNotes += ('{0}: 指定软件源「{1}」不可用：{2}' -f $id, $sourceName, $reason)
                    $parameterFailed = $true
                    $failCount++
                    continue
                }
                $targetRow = Copy-WinstObjectShallow -InputObject $targetRow
                $targetRow['Sources'] = @($selected[0])
            }

            $one = Invoke-WinstInstallTarget -Context $Context -Row $targetRow -Force:$force -Overwrite:$overwrite `
                -Keep $keep -DownloadOnly:$DownloadOnly -Yes:$yes -AutoPickSource:([bool]($yes -or $sourceName)) -KillRunning:$kill `
                -FilesOnly:$filesOnly -ForceSystemItems:$forceSystemItems
            if ($one.Cancelled) { $skipCount++; continue }
            if (-not $one.Ok) {
                $executionFailed = $true
                if ($one.Network) { $networkFailed = $true }
                $failCount++
                # 原因已由 Invoke-WinstInstallTarget 就地打印时不再重复，避免同一屏出现两遍
                if (-not [bool]$one.FailureShown) {
                    $reason = [string]$one.Error
                    if (-not $reason) { $reason = [string]$one.Message }
                    if (-not $reason) { $reason = '未知原因' }
                    $failureNotes += ('{0}: {1}' -f $id, $reason)
                }
                continue
            }
            if ($one.Skipped) {
                $skipCount++
                if ([string]$one.Message) { $skipNotes += ('{0}: {1}' -f $id, [string]$one.Message) }
                continue
            }
            $wasDownload = ((Get-WinstRowType -Row $targetRow -SourceName (Get-EntryString -Entry $one -Key 'Source')) -eq 'download')
            $okCount++
            if ($wasDownload) { $downloadOkCount++ }
        } catch [System.Management.Automation.PipelineStoppedException] { throw
        } catch {
            $parameterFailed = $true
            $cause = $_.Exception
            while ($cause) {
                if ($cause -is [Net.WebException] -or $cause.GetType().FullName -eq 'System.Net.Http.HttpRequestException') { $networkFailed = $true; break }
                $cause = $cause.InnerException
            }
            $failCount++
            $failureNotes += ('{0}: {1}' -f $id, $_.Exception.Message)
        }
    }

    Write-Host ''
    if ($options -and $options.DryRun) {
        $summaryParts = @(('预览通过 {0}' -f $okCount))
    } else {
        $summaryParts = @(('成功 {0}' -f $okCount))
        if ($downloadOkCount -gt 0) { $summaryParts += ('其中已下载软件包 {0}' -f $downloadOkCount) }
    }
    $summaryParts += @(('跳过 {0}' -f $skipCount), ('失败 {0}' -f $failCount))
    Write-Host ('  汇总: {0}' -f ($summaryParts -join ' / ')) -ForegroundColor $(if ($failCount -gt 0) { 'Yellow' } else { 'Gray' })
    foreach ($note in @($failureNotes)) {
        Write-Host ('    失败原因: {0}' -f $note) -ForegroundColor Red
    }
    foreach ($note in @($skipNotes)) {
        Write-Host ('    跳过原因: {0}' -f $note) -ForegroundColor DarkYellow
    }

    if ($networkFailed) { return 2 }
    if ($executionFailed) { return 3 }
    if ($parameterFailed -or [int]$refresh.Failed -gt 0) { return 1 }
    return 0
}
