#Requires -Version 5.1

function Test-WinstNetworkException {
    param([Exception]$Exception)

    while ($Exception) {
        if ($Exception -is [Net.WebException] -or $Exception.GetType().FullName -eq 'System.Net.Http.HttpRequestException') {
            return $true
        }
        $Exception = $Exception.InnerException
    }
    return $false
}

function Write-WinstInstallSummary {
    param([string[]]$Parts, [int]$Failed)

    Write-Host ('  汇总: {0}' -f ($Parts -join ' / ')) -ForegroundColor $(if ($Failed -gt 0) { 'Yellow' } else { 'Gray' })
}

function Get-WinstDownloadOrder {
    # 只提前有可用直链的目标，两组内部沿用用户选定的顺序。
    param($Targets, $Batch)

    $rest = New-Object 'System.Collections.Generic.List[object]'
    foreach ($target in $Targets) {
        $priority = $false
        if ($target['RequiredSessions']) {
            foreach ($key in $target.RequiredSessions.Keys) {
                if ($Batch.Sessions[$key]['Priority']) { $priority = $true; break }
            }
        }
        if ($priority) { $target }
        else { $rest.Add($target) }
    }
    $rest
}

function Invoke-WinstBatchItem {
    # 准备成功只登记直链需求。准备失败或执行结束时，立即展示本项结果。
    param($Context, $Target, [switch]$Prepare, [switch]$Multiple)

    try {
        if ($Prepare) {
            $Target.RequiredSessions = New-WinstOrdinalDictionary
            $Target.ToolSessions = New-WinstOrdinalDictionary
            $Target.Files = New-WinstOrdinalDictionary
        } elseif ($Target['Detail']) {
            $detail = $Target.Detail
            Show-WinstPlanDetail -Context $Context @detail
            if ($Target['Notice']) { Write-Host ('    {0}' -f $Target.Notice) -ForegroundColor DarkYellow }
        } elseif ($Target['Title'] -or $Multiple) {
            $title = $Target['Title']
            if (-not $title) { $title = '{0}（{1}）' -f $Target.Row.Name, $Target.Row.Id }
            Write-Host ''
            Write-Host ('  —— {0} ——' -f $title) -ForegroundColor Cyan
        }
        $install = Invoke-WinstInstallTarget -Context $Context -Target $Target -Prepare:$Prepare
    } catch [System.Management.Automation.PipelineStoppedException] { throw }
    catch {
        $install = @{
            Ok = $false; Cancelled = $false; Preview = $false; Skipped = $false
            Network = Test-WinstNetworkException -Exception $_.Exception
            Error = $_.Exception.Message; Message = ''
        }
    }
    if ($Prepare -and $install.Ok -and -not $install.Cancelled) { return }

    $Target.Result = $install
    $install.Source = $Target.Parameters.SourceName
    $shown = $Target['SkipReason'] -and $Target['SkipReason'] -ceq $install.Message
    Write-WinstInstallTargetResult -Install $install -SkipReasonShown:$shown -Id $Target.Parameters.Plan.id
}

function Invoke-WinstInstallBatch {
    <#
    .SYNOPSIS
        按需收集直链，逐项展示计划、执行并报告结果。各入口从目标的 Result 汇总计数。
    #>
    param([hashtable]$Context, [array]$Targets)

    $ready = @(foreach ($target in $Targets) {
        if ($target.Parameters) { $target }
        elseif (-not $target.Result.Cancelled -and -not $target.Result.FailureShown) {
            Write-WinstInstallTargetResult -Install $target.Result -Id $target.Row.Id
        }
    })
    if (-not $ready.Count) { return }

    $options = Get-WinstState -Name WinstOptions
    $online = -not ($options -and ($options.Offline -or $options.DryRun))
    try {
        if ($online) {
            $batch = New-WinstDownloadBatch
            $null = Set-WinstState -Name WinstDownloadBatch -Value $batch
            $requests = @(foreach ($target in Get-WinstPasteTargets -Context $Context -Targets $ready -Batch $batch) {
                Invoke-WinstBatchItem -Context $Context -Target $target -Prepare
                if ($target.Result) { continue }
                @{ Required = $target.RequiredSessions; Tools = $target.ToolSessions; Files = $target.Files }
            })

            # 只有彼此独立的下载可以整项提前。安装和依赖只预取手贴主包，仍按原顺序执行。
            $direct = $requests.Count -and -not @($ready | Where-Object { -not $_.Parameters.DownloadOnly -or $_.Dependencies.Count }).Count
            Start-WinstDownloadBatch -Context $Context -Requests $requests -Direct:$direct
            if ($direct) { $ready = @(Get-WinstDownloadOrder -Targets $ready -Batch $batch) }
        }

        :execute foreach ($target in $ready) {
            if ($target.Result) { continue }
            if ($target['RequiredSessions']) {
                foreach ($key in $target.RequiredSessions.Keys) {
                    $session = $batch.Sessions[$key]
                    $failure = $session.Failure
                    if (-not $failure) { continue }

                    # 收集或优先下载时已报告本体的失败原因。依赖失败还需指出受影响的目标。
                    $reason = [string]$failure.Error
                    if ($session.Id -cne $target.Parameters.Plan.id) {
                        $reason = '依赖「{0}」未完成，已跳过「{1}」。' -f $session.DisplayName, $target.Parameters.Plan.id
                        Write-Host ('  {0}' -f $reason) -ForegroundColor DarkYellow
                    }
                    $target.Result = @{
                        Ok = $false; Cancelled = [bool]$failure['Cancelled']; Preview = $false; Skipped = $false
                        Network = [bool]$failure['Network']; Error = $reason; Message = $reason; Source = $target.Parameters.SourceName
                    }
                    continue execute
                }
            }
            Invoke-WinstBatchItem -Context $Context -Target $target -Multiple:($Targets.Count -gt 1)
        }
        if ($online) { Write-WinstDownloadRetrySummary }
    } finally {
        if ($online) {
            foreach ($session in $batch.Sessions.Values) { $session.Url = '' }
            $null = Set-WinstState -Name WinstDownloadBatch -Value $null
        }
    }
}
