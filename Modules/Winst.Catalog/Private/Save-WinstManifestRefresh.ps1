#Requires -Version 5.1

function Save-WinstManifestRefresh {
    <#
    .SYNOPSIS
        落盘：需要时写清单缓存，并改写 sidecar 的更新时间与解析锁。
    .OUTPUTS
        @{ Error; Apps }
    #>
    param([hashtable]$Context, [string]$Name, [string]$CachePath, [string]$Content, [switch]$WriteCache,
        [string]$TargetUrl, [string]$Version, $Apps, [string]$FetchedAt, $OnlySet, $Entries)

    # 每次刷新都改写更新时间（即使清单内容未变、复用缓存）：多机共用安装包位置时据此确认刷新时刻
    $record = @{
        Url = $TargetUrl; Version = $Version; FetchedAt = $FetchedAt
        ResolvedAt = [DateTime]::UtcNow.ToString('o'); Apps = @($Apps); HasApps = $true
    }
    try {
        Write-ManifestMeta -PkgDir $Context.PkgDir -Name $Name -Update {
            param($current)
            if ($OnlySet -and $current -and $current.HasApps) {
                # 未参与本次解析的条目从锁内快照读取，保留其它进程刚完成的下载登记。
                $resolvedApps = @($Apps | Where-Object { $OnlySet.Contains((Get-EntryString -Entry $_ -Key 'id')) })
                $record['Apps'] = (Merge-WinstOnDemandApps -Apps $resolvedApps -Entries $Entries -Meta $current).Apps
            }
            if ($WriteCache) { Write-FileAtomic -Path $CachePath -Content $Content }
            return $record
        }
    } catch {
        # 目标盘不可用（如映射盘在提权进程里看不到）与「真的写不进去」要分开报告：
        # 前者是可恢复的环境问题，提示用户换 UNC 路径；两者的共同点是本次解析结果仍然可用，
        # 调用方不应把它当成「刷新失败 → 下次再来一遍」。
        # 目录不允许写入（共享只读 / ACL 拒绝）同样重试也不会成功，一并按「本会话不再重复刷新」处理。
        $persistUnavailable = $false
        $message = $_.Exception.Message
        # HResult -2147024891 = 0x80070005 ACCESS_DENIED：系统语言不同也成立，不依赖本地化文案
        $denied = $false
        foreach ($candidate in @($_.Exception, $_.Exception.InnerException)) {
            if ($null -eq $candidate) { continue }
            if ($candidate -is [System.UnauthorizedAccessException] -or
                $candidate -is [System.Security.SecurityException] -or
                $candidate.HResult -eq -2147024891) { $denied = $true; break }
        }
        if ($denied -or $message -match '拒绝访问|Access is denied') {
            $persistUnavailable = $true
        }
        if ($message -match '目标盘当前不可用' -or
            $_.Exception -is [System.Management.Automation.DriveNotFoundException] -or
            $_.Exception -is [System.IO.DriveNotFoundException]) {
            $persistUnavailable = $true
        }
        $metaPath = Get-ManifestMetaPath -PkgDir $Context.PkgDir -Name $Name
        (Get-WinstState -Name WinstManifestSessionMeta)[$metaPath] = $record
        if ($persistUnavailable) { (Get-WinstState -Name WinstManifestPersistUnavailable)[$metaPath] = $true }
        Reset-WinstCatalogCache
        return @{ Error = ('写入缓存失败: {0}；本次解析结果仅在当前会话可用' -f $message) }
    }
    return @{ Error = ''; Apps = $record.Apps }
}
