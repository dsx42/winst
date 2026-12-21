#Requires -Version 5.1

function Expand-WinstArchiveLayout {
    <#
    .SYNOPSIS
        解开外层包和清单指定的内层包，再按 extractFiles 或 stripTopDir 选出交付目录。
    .DESCRIPTION
        `stripTopDir` 写的是「内层压缩包 + 包内路径」（如 `$PLUGINSDIR\app-64.7z\versions\*\`）时，
        逐段解析会在内层压缩包处停下，由本函数解开它、再在解开的目录里继续解析剩余段。
        这样包内位置随版本变化的目录（带版本号的目录）可以用通配定位，不要求清单写死版本号。

        内层压缩包本身是最后一段时（`stripTopDir` 只写内层压缩包），解开后的目录即交付目录——
        与既有行为一致。

        内层压缩包逐层解到 `.winst-inner`、`.winst-inner2`…（外层包根下已存在同名项时报错，
        不清空复用包内同名路径）。
    .OUTPUTS
        @{ Ok; Error; TempRoot; SourceDir; ExtractFailed }。成功后由调用方负责清理 TempRoot。
    #>
    param(
        [hashtable]$Context,
        [Parameter(Mandatory = $true)][string]$ArchivePath,
        [Parameter(Mandatory = $true)][string]$DestDir,
        $StripTopDir,
        [string[]]$ExtractFiles = @(),
        [string]$SevenZipPath = '',
        [switch]$Quiet
    )

    $result = @{ Ok = $false; Error = ''; TempRoot = ''; SourceDir = ''; ExtractFailed = $false }
    $paths = @($ExtractFiles | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    # 只有 stripTopDir 写非空字符串、且没有 extractFiles 时才需要「穿过内层压缩包」；
    # 其余情况沿用既有整理逻辑。Invoke-WinstFileStep 在子作用域执行脚本块，
    # 跨阶段传值必须走哈希表成员（普通变量赋值不会回传到父作用域）。
    $walkInner = ($paths.Count -eq 0 -and $StripTopDir -is [string] -and ([string]$StripTopDir).Trim())
    $walk = @{ Relative = '' }
    $phase = '解压'
    try {
        Invoke-WinstFileStep -Name $phase -Quiet:$Quiet -Action {
            $result.TempRoot = Initialize-WinstArchiveStage -DestDir $DestDir -InputPath $ArchivePath -Quiet:$Quiet
            Invoke-WinstFileStep -Name '解开外层包' -Quiet:$Quiet -Action {
                $expand = Expand-WinstPackageArchive -Context $Context -ArchivePath $ArchivePath -DestDir $result.TempRoot -SevenZipPath $SevenZipPath
                if (-not $expand.Ok) { $result.ExtractFailed = -not $expand.ValidationFailed; throw $expand.Error }
            }
            if (-not $walkInner) { return }

            $root = $result.TempRoot
            $remainder = [string]$StripTopDir
            $resolved = ''
            for ($level = 1; $level -le 8; $level++) {
                $safe = Resolve-WinstArchivePath -Root $root -Child $remainder -Label '软件源里的解压路径' -StopAtArchive
                if (-not $safe.Ok) { throw $safe.Error }
                if (-not $safe.ArchivePath) { $resolved = [string]$safe.Path; break }

                # 遇到内层压缩包：解开它，剩余段在新目录里继续解析（内层包本身是最后一段时即交付目录）。
                $innerName = '.winst-inner'
                if ($level -gt 1) { $innerName = ('.winst-inner{0}' -f $level) }
                $innerRoot = Join-WinstPath $result.TempRoot $innerName
                if (Test-WinstFileSystemPath -Path $innerRoot) {
                    throw ('压缩包包含内层解压保留名称 {0}，无法创建工作目录' -f $innerName)
                }
                Invoke-WinstFileStep -Name '解开内层包' -Quiet:$Quiet -Action {
                    $expand = Expand-WinstPackageArchive -Context $Context -ArchivePath $safe.ArchivePath -DestDir $innerRoot -SevenZipPath $SevenZipPath
                    if (-not $expand.Ok) { throw $expand.Error }
                }
                if (-not $safe.Remainder) { $resolved = $innerRoot; break }
                if ($level -eq 8) { throw 'stripTopDir 指向的内层压缩包嵌套层数过多（超过 8 层）' }
                $root = $innerRoot
                $remainder = [string]$safe.Remainder
            }
            if (-not $resolved) { throw ('软件源里的解压路径无法定位：{0}' -f $StripTopDir) }

            # 交付选择仍交给「整理」阶段：目录取内容，单文件集中到 .winst-layout。
            $prefix = $result.TempRoot.TrimEnd('\', '/') + '\'
            if (-not $resolved.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
                throw '选中的包内路径不在本次解压暂存目录内'
            }
            $walk.Relative = $resolved.Substring($prefix.Length)
        }
        $phase = '整理'
        $result.SourceDir = Invoke-WinstFileStep -Name $phase -Quiet:$Quiet -Action {
            if ($walkInner) {
                return (Resolve-WinstArchiveLayout -TempRoot $result.TempRoot -ExtractFiles @($walk.Relative))
            }
            Resolve-WinstArchiveLayout -TempRoot $result.TempRoot -StripTopDir $StripTopDir -ExtractFiles $paths
        }
        $result.Ok = $true
    } catch {
        $result.Error = ('{0}失败：{1}' -f $phase, $_.Exception.Message)
        if ($result.TempRoot) {
            try {
                Invoke-WinstFileStep -Name '删暂存' -Quiet:$Quiet -Action { Remove-WinstDirectoryTree -Path $result.TempRoot }
            } catch {
                $result.Error += ('；暂存清理失败（{0}）：{1}' -f $result.TempRoot, $_.Exception.Message)
                $result.ExtractFailed = $false
            }
        }
    }
    return $result
}
