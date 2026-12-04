#Requires -Version 5.1

function Remove-WinstDirectoryTree {
    <#
    .SYNOPSIS
        检查删除目标及祖先路径后，用一条命令删除整个目录；遇到瞬时访问拒绝或占用时做有限退避重试。
    #>
    param([Parameter(Mandatory = $true)][string]$Path)

    Assert-WinstSafeWritePath -Path $Path -Directory
    $item = Get-WinstFileSystemItem -Path $Path
    if (-not $item.PSIsContainer) { throw ('删除目标不是目录：' + $Path) }
    $target = 'FileSystem::' + $item.ExtendedPath
    $delays = @(200, 500, 1000, 1500)
    for ($attempt = 0; ; $attempt++) {
        try {
            if ($attempt -gt 0) {
                $current = Get-WinstFileSystemItem -Path $Path -AllowMissing
                if ($null -eq $current) { return }
                if (-not $current.PSIsContainer) { throw ('删除目标不是目录：' + $Path) }
            }
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction Stop
            return
        } catch {
            $base = $_.Exception.GetBaseException()
            $retryable = ($base -is [UnauthorizedAccessException]) -or
                (($base -is [IO.IOException]) -and ($base -isnot [IO.FileNotFoundException]) -and ($base -isnot [IO.DirectoryNotFoundException]))
            if (-not $retryable -or $attempt -ge $delays.Count) { throw }
            Start-Sleep -Milliseconds $delays[$attempt]
        }
    }
}
