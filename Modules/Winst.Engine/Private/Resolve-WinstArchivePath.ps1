#Requires -Version 5.1

function Resolve-WinstArchivePath {
    <#
    .SYNOPSIS
        把清单里的包内相对路径（stripTopDir / extractFiles 的单条）定位成暂存树里的实际路径，允许 * / ? 通配。
    .DESCRIPTION
        路径段校验仍由 Core 的 Split-WinstSafeChildSegments 负责（拒绝绝对路径、上级目录 `..`、
        非法名称、控制字符、`[` `]` 与越界），本函数只负责「逐段定位」：

          - 不含通配符：与原先一致，用 Resolve-WinstSafeChildPath 拼出子路径并确认存在；
          - 含通配符：改用 Resolve-WinstSafeChildPattern 校验，再逐段解析——普通段直接下钻，
            通配段枚举该目录条目按名称匹配（Windows 名称不区分大小写），**必须恰好命中一项**。

        命中多项即报错，不按顺序取第一个：包内多个版本目录并存时取错一个就会交付错误的版本。
        定位结果一律经 Assert-WinstSafeWritePath 复核整条路径链上的重解析点。

        `-StopAtArchive` 用于 stripTopDir 穿过内层压缩包的写法（如 `$PLUGINSDIR\app-64.7z\versions\*\`）：
        逐段解析时一旦落到「扩展名属于压缩包」的文件上就停下，把它作为 ArchivePath 返回，
        后面的段原样作为 Remainder 交给调用方——由调用方解开这个内层包、再在解开的目录里
        继续解析剩余段。中间段是普通文件（不是压缩包）时后面还有段，按「缺少所需路径」报错。
        不带该开关时不做这个判断：路径怎么写就怎么解析到最后一段。
    .OUTPUTS
        @{ Ok; Path; ArchivePath; Remainder; Error }
        ArchivePath / Remainder 仅在 -StopAtArchive 且确实遇到内层压缩包时非空。
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string]$Child,
        [string]$Label = '软件源里的解压路径',
        [switch]$StopAtArchive
    )

    $result = @{ Ok = $false; Path = ''; ArchivePath = ''; Remainder = ''; Error = '' }
    $pattern = ([string]$Child).Trim()
    $missing = ('压缩包缺少所需路径：' + $pattern)

    if ($pattern -notmatch '[*?]') {
        $safe = Resolve-WinstSafeChildPath -Root $Root -Child $pattern -Label $Label
        if (-not $safe.Ok) { $result.Error = [string]$safe.Error; return $result }
    } else {
        $safe = Resolve-WinstSafeChildPattern -Root $Root -Child $pattern -Label $Label
        if (-not $safe.Ok) { $result.Error = [string]$safe.Error; return $result }
    }

    $segments = @()
    foreach ($segment in @($pattern -split '[\\/]')) {
        $one = ([string]$segment).Trim()
        if (-not $one -or $one -eq '.') { continue }
        $segments += $one
    }
    if ($segments.Count -eq 0) { $result.Error = ('{0}为空：{1}' -f $Label, $pattern); return $result }

    $current = $Root
    try {
        for ($index = 0; $index -lt $segments.Count; $index++) {
            $one = $segments[$index]
            $isLast = ($index -eq $segments.Count - 1)
            # 中间段必须是目录：路径不存在或已经是文件时按「缺少所需路径」处理，不去枚举它。
            if (-not (Test-WinstFileSystemPath -Path $current -PathType Container)) { $result.Error = $missing; return $result }

            if ($one -notmatch '[*?]') {
                $candidate = Join-WinstPath $current $one
                if (-not (Test-WinstFileSystemPath -Path $candidate)) { $result.Error = $missing; return $result }
                $current = $candidate
            } else {
                $matched = @(Get-WinstChildItem -Path $current -ErrorAction Stop | Where-Object { $_.Name -like $one })
                if ($matched.Count -eq 0) { $result.Error = $missing; return $result }
                if ($matched.Count -gt 1) {
                    $names = @($matched | ForEach-Object { [string]$_.Name } | Sort-Object)
                    $result.Error = ('压缩包里的路径「{0}」命中了 {1} 项（{2}），无法确定要取哪一个' -f $pattern, $matched.Count, ($names -join '、'))
                    return $result
                }
                $current = [string]$matched[0].FullName
            }

            $isLeaf = (Test-WinstFileSystemPath -Path $current -PathType Leaf)
            if ($StopAtArchive -and $isLeaf -and (Test-WinstArchiveFileByExtension -Path $current)) {
                try { Assert-WinstSafeWritePath -Path $current } catch { $result.Error = $_.Exception.Message; return $result }
                $result.Ok = $true
                $result.Path = $current
                $result.ArchivePath = $current
                if (-not $isLast) { $result.Remainder = (@($segments[($index + 1)..($segments.Count - 1)]) -join '\') }
                return $result
            }
            if (-not $isLast -and $isLeaf) { $result.Error = $missing; return $result }
        }
    } catch {
        $result.Error = $_.Exception.Message
        return $result
    }

    try { Assert-WinstSafeWritePath -Path $current }
    catch { $result.Error = $_.Exception.Message; return $result }

    $result.Ok = $true
    $result.Path = $current
    return $result
}
