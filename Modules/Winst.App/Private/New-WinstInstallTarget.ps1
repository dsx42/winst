#Requires -Version 5.1

function New-WinstInstallTarget {
    <#
    .SYNOPSIS
        选定目标来源，确认本次操作及依赖，保存本批要执行的参数。
    .OUTPUTS
        已确认的目标含 Parameters 和 Dependencies。取消、无法选源或无法准备依赖时直接填写 Result。
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Context,
        [Parameter(Mandatory = $true)]$Row,
        [switch]$Force,
        [switch]$Overwrite,
        [string[]]$Keep = @(),
        [switch]$DownloadOnly,
        [switch]$Yes,
        [switch]$AutoPickSource,
        [switch]$KillRunning,
        [switch]$FilesOnly,
        [switch]$ForceSystemItems
    )

    $result = @{
        Ok = $false; Skipped = $false; Cancelled = $false; Network = $false
        Message = ''; Error = ''; Source = ''; Preview = $false
        # 选源失败时已给出具体提示，批次无需重复打印
        FailureShown = $false
    }

    $target = @{ Row = $Row; Parameters = $null; Result = $result; Dependencies = @(); AskReinstall = $false }
    $options = Get-WinstState -Name WinstOptions
    if ($options -and $options.Yes) { $Yes = $true; $AutoPickSource = $true }
    if (-not $Yes -and (Get-EntryBool $options 'NoPrompt')) {
        $result.Error = ('{0} 需要确认操作，使用 --yes --no-prompt 可跳过常规确认。' -f $Row['Id'])
        return $target
    }

    # 批量队列可能持有刷新前的行；取当前定义，同时保留调用方限定的来源范围与顺序。
    $rowId = [string]$Row['Id']
    $currentRows = (Get-WinstDependencyIndex -Context $Context)['Rows']
    if ($currentRows.Contains($rowId)) {
        $freshRow = Copy-WinstObjectShallow -InputObject $currentRows[$rowId]
        $freshRow['Sources'] = @(
            foreach ($source in @($Row['Sources'])) {
                foreach ($candidate in @($currentRows[$rowId]['Sources'])) {
                    if ([string]$candidate['Source'] -ieq [string]$source['Source']) { $candidate; break }
                }
            }
        )
        $Row = $freshRow
        $chosen = Select-WinstRowSource -Row $Row -AutoPick:$AutoPickSource
    } else {
        $chosen = @{ Ok = $false; Cancelled = $false; Error = ('软件源里没有找到「{0}」这个软件，请返回列表重新选择。' -f $rowId) }
    }
    if ($chosen.Cancelled) { $result.Cancelled = $true; return $target }
    if (-not $chosen.Ok) {
        $result.Error = [string]$chosen.Error
        if (-not $result.Error) { $result.Error = '软件源里没有可用的版本信息' }
        # 提前返回也必须把原因说出来：调用方（菜单汇总 / CLI）只报失败条数，
        # 不打印就等于「直接显示失败 1」而没有任何线索。
        Write-Host ''
        Write-Host ('  失败: {0} 没有可安装的版本 —— {1}' -f [string]$Row['Name'], $result.Error) -ForegroundColor Red
        Write-Host '  可到「高级功能 → 管理软件源」里刷新软件源后重试；若提示某个来源出错，先修好那个软件源。' -ForegroundColor DarkGray
        $result.FailureShown = $true
        return $target
    }

    $entry = $chosen.Entry
    $sourceName = [string]$entry['Source']
    $plan = $entry['Plan']
    $result.Source = $sourceName

    $offline = $options -and $options.Offline
    if ($offline) {
        try {
            $cachedVersion = Get-WinstOfflinePackageVersion -Context $Context -Plan $plan
            if ($cachedVersion -and -not $DownloadOnly -and (Get-EntryString -Entry $plan -Key 'type') -ne 'download') {
                $plan = Get-WinstCachedInstallPlan -Context $Context -Plan $plan -CachedVersion $cachedVersion
            }
        } catch {
            $result.Error = $_.Exception.Message
            return $target
        }
    }

    while ($true) {
        $stateRead = Read-WinstState -InstallRoot $Context.InstallRoot
        $planId = Get-EntryString -Entry $plan -Key 'id'
        $ledgerNow = Get-WinstInstalledApp -State $stateRead.State -Id $planId

        $isDownloadPlan = (Get-EntryString -Entry $plan -Key 'type') -eq 'download'
        $downloadMode = [bool]$DownloadOnly -or $isDownloadPlan

        $forceInstall = ([bool]$Force -and -not $isDownloadPlan)
        $actionText = '安装'
        if ($downloadMode) { $actionText = '下载' }

        # 本机已装版本 / 软件源版本：决定提示是「安装」还是「更新到 x.y ↑」
        $installedVersion = Get-EntryString -Entry $ledgerNow -Key 'version'
        $fromPackage = Get-EntryBool -Entry $plan -Key 'versionFromPackage'
        if ($offline) {
            $planVersion = $cachedVersion
        } elseif ($fromPackage) {
            $snap = Get-WinstUpdateEntrySnapshot -Chosen $entry -InstalledVersion $installedVersion
            $planVersion = $snap.Latest
        } else {
            $planVersion = Get-EntryString -Entry $plan -Key 'version'
        }
        $isUpgrade = $false
        if (-not $downloadMode -and $installedVersion -and $planVersion) {
            if ((Compare-WinstVersion -A $planVersion -B $installedVersion) -gt 0) { $isUpgrade = $true }
        }

        try {
            $deps = Get-WinstInstallTargetDependencies -Context $Context -Plan $plan -State $stateRead.State
            if (-not $deps.Ok) {
                $result.Error = $deps.Error
                $result.Network = $deps.Network
                return $target
            }
            $depSteps = $deps.Steps
        } catch [System.Management.Automation.PipelineStoppedException] { throw }
        catch {
            $result.Error = $_.Exception.Message
            return $target
        }
        # 需要逐项确认时先给用户看计划。已确认的目标等执行到该项再展示。
        $detail = @{
            Plan = $plan; SourceName = $sourceName; IsUpgrade = $isUpgrade; UseCacheVersion = $offline
            DownloadOnly = $downloadMode; Dependencies = $depSteps
        }
        if ($isDownloadPlan) {
            $ignoredOptions = @()
            if ($Force) { $ignoredOptions += '--force' }
            if ($Overwrite) { $ignoredOptions += '--overwrite' }
            if (@($Keep).Count -gt 0) { $ignoredOptions += '--keep' }
            $detail['IgnoredOptions'] = $ignoredOptions
        }
        if ($Yes) {
            $target['Detail'] = $detail
        } else {
            Show-WinstPlanDetail -Context $Context @detail -StateRead $stateRead
            if ($FilesOnly -and -not $downloadMode) {
                Write-Host '    仅更新文件：环境变量 / PATH 保持原样；快捷方式只修正不新建' -ForegroundColor DarkYellow
            }
        }

        # 版本相同但配套文件有变化 → 先提示「附加文件有更新」，确认后只更新这些文件
        $companionInfo = $null
        if (-not $Yes -and -not $downloadMode -and -not $forceInstall -and $installedVersion -and $planVersion -and -not $isUpgrade) {
            $companionInfo = Get-WinstCompanionUpdateInfo -Context $Context -Plan $plan
            if ($companionInfo.CompanionsOnly) {
                Write-Host ('    附加文件有更新（{0} 个）: {1}' -f $companionInfo.ChangedCount, ($companionInfo.Names -join '、')) -ForegroundColor DarkYellow
            }
        }
        $companionOnlyPrompt = ($companionInfo -and $companionInfo.CompanionsOnly)

        if (-not $Yes) {
            $confirm = Show-WinstInstallTargetConfirm -Row $Row -ActionText $actionText -PlanVersion $planVersion `
                -InstalledVersion $installedVersion -IsUpgrade $isUpgrade -CompanionOnlyPrompt $companionOnlyPrompt `
                -CompanionInfo $companionInfo -FilesOnly:($FilesOnly -and -not $downloadMode)
            if ($confirm.Refresh) {
                if (Invoke-WinstSoftwareSourceRefresh -Context $Context -Id $planId) {
                    $rowById = Get-WinstCatalogRowMap -Context $Context
                    $freshEntry = $null
                    if ($rowById.Contains($planId)) {
                        $Row = $rowById[$planId]
                        foreach ($candidate in @($Row['Sources'])) {
                            if ([string]$candidate['Source'] -ieq $sourceName) { $freshEntry = $candidate; break }
                        }
                    }
                    if (-not $freshEntry -or -not [bool]$freshEntry['Ok']) {
                        $result.Error = ('刷新后软件源「{0}」里没有「{1}」的可用版本，请返回列表重新选择。' -f $sourceName, $planId)
                        if ($freshEntry -and [string]$freshEntry['Error']) { $result.Error += (' 原因: {0}' -f [string]$freshEntry['Error']) }
                        Write-Host ('  失败: {0}' -f $result.Error) -ForegroundColor Red
                        $result.FailureShown = $true
                        return $target
                    }
                    $entry = $freshEntry
                    $plan = $entry['Plan']
                }
                continue
            }
            if (-not $confirm.Proceed) {
                $result.Cancelled = $true
                return $target
            }
        }
        break
    }

    if ($isDownloadPlan) {
        $Overwrite = $false
        $Keep = @()
    }

    $target.Result = $null
    $target.Row = $Row
    $target.Dependencies = $depSteps
    $target.AskReinstall = -not $Yes -and -not $downloadMode -and -not $forceInstall
    $target.Parameters = @{
        Plan = $plan; SourceName = $sourceName; Force = $forceInstall
        Overwrite = $Overwrite; Keep = $Keep; DownloadOnly = $downloadMode; KillRunning = $KillRunning
        FilesOnly = $FilesOnly; ForceSystemItems = $ForceSystemItems; CompanionOnly = $companionOnlyPrompt
    }
    return $target
}
