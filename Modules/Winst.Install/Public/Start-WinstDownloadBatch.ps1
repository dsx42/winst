#Requires -Version 5.1

function Start-WinstDownloadBatch {
    <#
    .SYNOPSIS
        集中预检已有恢复地址并收集所缺直链，完成全部输入后再开始本批传输。
    .PARAMETER Requests
        各目标必需的会话键、引导工具会话键和文件计划。准备失败的目标不参加收集。
    #>
    param([hashtable]$Context, [array]$Requests)

    $batch = Get-WinstState -Name WinstDownloadBatch
    $options = Get-WinstState -Name WinstOptions
    if (-not $batch -or $batch.Started -or ($options -and ($options.Offline -or $options.DryRun))) { return }

    $active = Get-WinstActiveDownloads -Batch $batch -Requests $Requests
    $sessions = @(foreach ($key in $batch.Sessions.Keys) {
        if ($active.Sessions.Contains($key)) { $batch.Sessions[$key] }
    })
    foreach ($session in $sessions) {
        if (-not $session.Url) { continue }
        Write-Host ('  核对 {0} 的恢复任务（{1}）' -f $session.DisplayName, $session.Name)
        try { $result = Request-WinstPackageUrl -Context $Context -Session $session }
        catch [Management.Automation.PipelineStoppedException] { throw }
        catch { $result = @{ Ok = $false; Error = $_.Exception.Message; Network = $false } }
        if (-not $result.Ok -and -not $result['NeedInput']) {
            $session.Failure = $result
            Write-Host ('    {0}' -f $result.Error) -ForegroundColor Red
        }
    }
    $pending = @($sessions | Where-Object { -not $_.Url -and -not $_.Failure })
    $downloads = @($active.Files.Values | Where-Object { $_ }).Count
    Write-Host ('  本批目标 {0} 项，需下载 {1} 个文件，可复用 {2} 个文件，需要粘贴 {3} 条直链。' -f `
        $Requests.Count, $downloads, ($active.Files.Count - $downloads), $pending.Count)
    $interactive = -not ($options -and $options['NoPrompt']) -and (Test-WinstTerminalInput)
    $number = 0
    foreach ($session in $pending) {
        $number++
        Write-Host ('  [{0}/{1}] {2}    {3}' -f $number, $pending.Count, $session.DisplayName, $session.Name)
        if ($interactive) {
            try { $result = Request-WinstPackageUrl -Context $Context -Session $session -AllowInput }
            catch [Management.Automation.PipelineStoppedException] { throw }
            catch { $result = @{ Ok = $false; Error = $_.Exception.Message; Network = $false } }
            if ($result['EndInput']) { $interactive = $false }
        } else {
            $result = @{ Ok = $false; Network = $false; Error = '当前禁用输入或没有可读的交互终端，无法获取下载直链。' }
        }
        if ($result.Ok) { Write-Host '    链接检查通过。' -ForegroundColor Green }
        else {
            $session.Failure = $result
            Write-Host ('    {0}' -f $result.Error) -ForegroundColor Yellow
        }
    }

    $batch.Started = $true
    if (-not $sessions.Count) { return }
    $active = Get-WinstActiveDownloads -Batch $batch -Requests $Requests
    Set-WinstDeferredDownloads -Batch $batch -Active $active
    $ready = @($active.Sessions.Values)
    $skipped = @($sessions | Where-Object { $_.Failure -and $_.Failure['Cancelled'] })
    $failed = @($sessions | Where-Object { $_.Failure -and -not $_.Failure['Cancelled'] })
    foreach ($session in $failed) { $batch.RetryIds[$session.Id] = $true }
    foreach ($group in @(@{ Label = '可继续'; Items = $ready }, @{ Label = '跳过'; Items = $skipped }, @{ Label = '失败'; Items = $failed })) {
        if ($group.Items.Count) {
            Write-Host ('    {0} {1} 项：{2}' -f $group.Label, $group.Items.Count, (($group.Items | ForEach-Object { $_.DisplayName }) -join '、'))
        }
    }
    Write-Host '  直链收集完成，后续无需再次粘贴。'

    # 引导包先于其它手贴主包。普通文件和附件由各安装入口按依赖顺序取用。
    $priority = @($active.Sessions.Keys | Where-Object { -not $batch.Sessions[$_].Deferred })
    $bootstrap = @($priority | Where-Object { $batch.Sessions[$_].Bootstrap })
    $ordinary = @($priority | Where-Object { -not $batch.Sessions[$_].Bootstrap })
    foreach ($key in ($bootstrap + $ordinary)) {
        if (-not $active.Sessions.Contains($key)) { continue }
        $session = $active.Sessions[$key]
        Write-Host ('  优先下载 {0}（{1}）' -f $session.DisplayName, $session.Name)
        try { $result = Save-WinstPriorityDownload -Context $Context -Session $session }
        catch [Management.Automation.PipelineStoppedException] { throw }
        catch { $result = @{ Ok = $false; Error = $_.Exception.Message; Network = $false } }
        if (-not $result.Ok) {
            $session.Failure = $result
            if (-not $result['Cancelled']) { $batch.RetryIds[$session.Id] = $true }
            $active = Get-WinstActiveDownloads -Batch $batch -Requests $Requests
        }
        $session.Url = ''
    }
}
