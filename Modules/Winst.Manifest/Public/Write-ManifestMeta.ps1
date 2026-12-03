#Requires -Version 5.1

function Write-ManifestMeta {
    <#
    .SYNOPSIS
        内容变化时原子写入 sidecar 元数据：{ url, version, fetchedAt, resolvedAt, apps }（UTF-8 无 BOM）。
    .DESCRIPTION
        apps 为逐软件的解析锁：刷新时按各来源解析出
        最新版本，以及「下载 → 解压/安装 → 复制/移动 → 环境变量 → 安装后命令 → 版本检测 → 卸载」
        全流程的实际内容。
        写入按来源加锁，在锁内重读磁盘记录。修改块返回更新后的记录；无返回值时跳过写入。
    #>
    param(
        [string]$PkgDir,
        [string]$Name,
        [Parameter(Mandatory = $true)][scriptblock]$Update
    )

    $path = Get-ManifestMetaPath -PkgDir $PkgDir -Name $Name
    $lockPath = $path + '.lock'
    $dir = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) {
        Assert-WinstSafeWritePath -Path $lockPath
        $null = New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop
    }
    $stream = Open-WinstFileLock -Path $lockPath -Description '软件源解析锁写入锁'
    try {
        $meta = & $Update (Read-ManifestMeta -PkgDir $PkgDir -Name $Name -DiskOnly)
        if (-not $meta) { return }
        $obj = [ordered]@{ url = $meta.Url; version = $meta.Version; fetchedAt = $meta.FetchedAt }
        if ($meta.ResolvedAt) { $obj['resolvedAt'] = $meta.ResolvedAt }
        $obj['apps'] = @($meta.Apps)
        $written = Write-WinstJsonFileIfChanged -Path $path -InputObject $obj
    } finally {
        $stream.Dispose()
    }

    $sessionMeta = Get-WinstState -Name WinstManifestSessionMeta
    $hadSessionMeta = ($null -ne $sessionMeta -and $sessionMeta.ContainsKey($path))
    if ($hadSessionMeta) { $sessionMeta.Remove($path) }
    $unavailable = Get-WinstState -Name WinstManifestPersistUnavailable
    if ($null -ne $unavailable) { $unavailable.Remove($path) }

    # 磁盘记录变化或会话覆盖被移除时，软件清单汇总缓存必须重建。
    if ($written -or $hadSessionMeta) { Reset-WinstCatalogCache }
}
