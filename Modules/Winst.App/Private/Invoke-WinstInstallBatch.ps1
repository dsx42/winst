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

function Get-WinstInstallFailureReason {
    param($Result)

    $reason = [string]$Result.Error
    if (-not $reason) { $reason = [string]$Result.Message }
    if (-not $reason) { return '未知原因' }
    return $reason
}

function Write-WinstInstallSummary {
    param([string[]]$Parts, [int]$Failed, [string[]]$FailureNotes, [string[]]$SkipNotes)

    Write-Host ('  汇总: {0}' -f ($Parts -join ' / ')) -ForegroundColor $(if ($Failed -gt 0) { 'Yellow' } else { 'Gray' })
    foreach ($note in $FailureNotes) { Write-Host ('    失败原因: {0}' -f $note) -ForegroundColor Red }
    foreach ($note in $SkipNotes) { Write-Host ('    跳过原因: {0}' -f $note) -ForegroundColor DarkYellow }
}

function Invoke-WinstInstallBatch {
    <#
    .SYNOPSIS
        本次操作共用一个内存批次。依次准备、收集、执行，各入口从目标的 Result 读取最终结果。
    #>
    param([hashtable]$Context, [array]$Targets)

    $ready = @($Targets | Where-Object { $_.Parameters })
    if (-not $ready.Count) { return }

    $options = Get-WinstState -Name WinstOptions
    $online = -not ($options -and ($options.Offline -or $options.DryRun))
    try {
        if ($online) {
            $batch = New-WinstDownloadBatch
            $null = Set-WinstState -Name WinstDownloadBatch -Value $batch
            foreach ($target in $ready) {
                $target.RequiredSessions = New-WinstOrdinalDictionary
                $target.ToolSessions = New-WinstOrdinalDictionary
                $target.Files = New-WinstOrdinalDictionary
            }
        }
        foreach ($prepare in @($true, $false)) {
            if ($prepare -and -not $online) { continue }
            if (-not $prepare -and $online) {
                $requests = @(foreach ($target in $ready) {
                    if ($target.Result) { continue }
                    @{
                        Required = $target.RequiredSessions
                        Tools = $target.ToolSessions
                        Files = $target.Files
                    }
                })
                if ($requests.Count) { Start-WinstDownloadBatch -Context $Context -Requests $requests }
            }
            foreach ($target in $ready) {
                if ($target.Result) { continue }
                try {
                    $install = $null
                    if (-not $prepare -and $online) {
                        foreach ($key in $target.RequiredSessions.Keys) {
                            $session = $batch.Sessions[$key]
                            if (-not $session.Failure) { continue }
                            $failure = $session.Failure
                            $reason = [string]$failure.Error
                            if ($session.Id -cne $target.Parameters.Plan.id) {
                                $reason = ('依赖「{0}」未完成：{1}' -f $session.DisplayName, $reason)
                            }
                            $install = @{
                                Ok = $false; Cancelled = [bool]$failure['Cancelled']; Preview = $false; Skipped = $false
                                Network = [bool]$failure['Network']; Error = $reason; Message = $reason
                            }
                            break
                        }
                    }
                    if (-not $install) {
                        $install = Invoke-WinstInstallTarget -Context $Context -Target $target -Prepare:$prepare
                    }
                } catch [System.Management.Automation.PipelineStoppedException] { throw }
                catch {
                    $network = Test-WinstNetworkException -Exception $_.Exception
                    $install = @{
                        Ok = $false; Cancelled = $false; Preview = $false; Skipped = $false
                        Network = $network; Error = $_.Exception.Message; Message = ''
                    }
                }
                if ($prepare -and $install.Ok -and -not $install.Cancelled) { continue }

                $target.Result = $install
                $install.Source = $target.Parameters.SourceName
                if ($target['Row']) {
                    $shown = $target['SkipReason'] -and $target['SkipReason'] -ceq $install.Message
                    Write-WinstInstallTargetResult -Install $install -SkipReasonShown:$shown -Id $target.Row.Id
                    $install.FailureShown = -not $install.Ok -and -not $install.Skipped -and -not $install.Cancelled
                }
            }
        }
        if ($online) { Write-WinstDownloadRetrySummary }
    } finally {
        if ($online) {
            foreach ($session in $batch.Sessions.Values) { $session.Url = '' }
            $null = Set-WinstState -Name WinstDownloadBatch -Value $null
        }
    }
}
