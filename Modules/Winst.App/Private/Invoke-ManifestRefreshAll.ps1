#Requires -Version 5.1

function Invoke-ManifestRefreshAll {
    <#
    .SYNOPSIS
        刷新全部软件源，逐个输出结果与汇总。
    .DESCRIPTION
        供「管理软件源」的 a 键使用。离线模式下直接说明原因并返回，不做任何联网尝试。

    .OUTPUTS
        @{ Failed = <int>; Network = <bool>; ResolveFailed = <int>; Retained = <int> }
    #>
    param([Parameter(Mandatory = $true)][hashtable]$Context, [object[]]$Sources)

    $result = @{ Failed = 0; Network = $false; ResolveFailed = 0; Retained = 0 }

    $options = Get-WinstState -Name WinstOptions
    if ($options -and $options.Offline) {
        Write-Host '  当前为离线模式（--offline），刷新软件源需要联网。' -ForegroundColor Yellow
        Write-Host '  离线安装需要已有的解析结果和安装包。本地清单也须先移除 --offline 并刷新一次。' -ForegroundColor DarkGray
        return $result
    }

    $title = '刷新软件源'
    if (-not $PSBoundParameters.ContainsKey('Sources')) {
        $title = '刷新全部软件源'
        $sources = @(Get-ManifestSourceList -Context $Context)
    }

    Write-Section $title

    foreach ($source in $sources) {
        $one = Invoke-ManifestRefreshSource -Context $Context -Source $source
        if (-not $one.Ok) {
            $result.Failed++
            if ($one.Network) { $result.Network = $true }
        }
        $result.ResolveFailed += [int]$one.ResolveFailed
        $result.Retained += [int]$one.Retained
    }

    Write-Host ''
    Write-Host ('  汇总: 成功 {0} / 失败 {1}' -f ($sources.Count - $result.Failed), $result.Failed) -ForegroundColor Gray
    # 源内条目解析失败不属于「源刷新失败」，但也不能显示成一切正常：单独说明条数。
    if ($result.ResolveFailed -gt 0) {
        Write-Host ('  其中有 {0} 个软件没能读到可用版本（详见上面的软件清单汇总）。' -f $result.ResolveFailed) -ForegroundColor Yellow
    }
    if ($result.Retained -gt 0) {
        Write-Host ('  另有 {0} 个软件本次检测失败、沿用上次成功结果（版本不是本次读到的）。' -f $result.Retained) -ForegroundColor Yellow
    }
    return $result
}
