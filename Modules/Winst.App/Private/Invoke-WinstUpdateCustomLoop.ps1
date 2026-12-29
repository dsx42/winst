#Requires -Version 5.1

function Invoke-WinstUpdateCustomLoop {
    <#
    .SYNOPSIS
        逐条「单独选更新方式与来源」：选择方式或来源时回车 / b，即按默认方式与来源更新。
    .OUTPUTS
        @{ Executed; Updated; Failed }
    #>
    param([hashtable]$Context, [string[]]$Targets, $Items)

    $result = @{ Executed = $false; Updated = 0; Failed = 0 }

    if ($null -eq $Items) {
        $overview = Get-WinstInstalledListOverview -Context $Context -NoWarning
        if (-not $overview.Ok) { return $result }
        $Items = @($overview.Items)
    }
    $itemById = New-WinstOrdinalDictionary
    foreach ($one in @($Items)) {
        $oneId = [string]$one['Id']
        if ($oneId -and -not $itemById.Contains($oneId)) { $itemById[$oneId] = $one }
    }

    $choices = New-WinstOrdinalDictionary
    foreach ($id in @($Targets)) {
        if ((Get-WinstState -Name WinstQuitRequested)) { return $result }
        $item = $null
        if ($itemById.Contains($id)) { $item = $itemById[$id] }
        if (-not $item) {
            Write-Host ('  {0}: 已跳过：安装记录里没有这个软件。' -f $id) -ForegroundColor DarkYellow
            $result.Failed++
            continue
        }

        $choice = $null
        if ($item['Row']) {
            $choice = Select-WinstCustomUpdate -Context $Context -Item $item
        }
        if ((Get-WinstState -Name WinstQuitRequested)) { return $result }
        if (-not $choice) {
            Write-Host ('  将按默认来源更新「{0}」（更新方式为{1}）。' -f $item['DisplayName'], (Get-WinstUpdateModeName -Context $Context)) -ForegroundColor Gray
            $choice = @{ Yes = $true }
        }
        $choices[$id] = $choice
    }

    if ($choices.Count) {
        $done = Invoke-WinstUpdateTargets -Context $Context -Ids @($choices.Keys) -Choices $choices
        $result.Executed = $true
        $result.Updated = [int]$done.Updated
        $result.Failed += [int]$done.Failed
        if (-not $done.Ok -and -not $done.Failed) {
            Write-Host ('  更新未完成（退出码 {0}）。' -f $done.ExitCode) -ForegroundColor Red
            $result.Failed++
        }
    }
    return $result
}
