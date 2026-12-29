#Requires -Version 5.1

function Read-WinstList {
    <#
    .SYNOPSIS
        读取行式清单文件。
    .DESCRIPTION
        空行忽略；`#` 开头为注释（去掉行首尾空白后保留，保存时统一写回文件开头）；其余每行 `id` 或 `id==版本`。
        同一 id 只保留第一次出现。完整套件可指定 -RejectVersionConflict 拒绝互相冲突的固定版本。
        无法识别的行计入 BadLines（保存时会丢弃，调用方需提示）。
        文件不存在时返回成功 + 空清单（便于「新建」场景）。
    .OUTPUTS
        @{ Ok; Error; Exists; Entries = @( @{ Id; Version } ); CommentLines; BadLines }
    #>
    param([Parameter(Mandatory = $true)][string]$Path, [switch]$CountOnly, [switch]$RejectVersionConflict)

    $result = @{ Ok = $false; Error = ''; Exists = $false; Count = 0; Entries = @(); CommentLines = @(); BadLines = @() }

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { $result.Ok = $true; return $result }
    $result.Exists = $true

    $seen = New-WinstOrdinalDictionary
    if (-not $CountOnly) {
        $entries = New-Object 'System.Collections.Generic.List[object]'
        $comments = New-Object 'System.Collections.Generic.List[string]'
        $bad = New-Object 'System.Collections.Generic.List[string]'
    }
    try {
        foreach ($line in [IO.File]::ReadLines($Path, [Text.Encoding]::UTF8)) {
            $text = [string]$line
            $trimmed = $text.Trim()
            if (-not $trimmed) { continue }
            if ($trimmed.StartsWith('#')) { if (-not $CountOnly) { $comments.Add($trimmed) }; continue }

            $id = $trimmed
            $pos = $trimmed.IndexOf('==')
            if ($pos -ge 0) {
                $id = $trimmed.Substring(0, $pos).Trim()
            }
            # id 会进入台账 / 依赖解析 / 缓存目录：单层名字、长度与保留设备名在这里就挡住，坏行计入 BadLines
            if (-not $id -or -not (Test-WinstSafePathSegment -Name $id)) { if (-not $CountOnly) { $bad.Add($trimmed) }; continue }
            $version = ''
            if ($pos -ge 0) { $version = $trimmed.Substring($pos + 2).Trim() }
            if ($seen.Contains($id)) {
                if ($RejectVersionConflict -and $version) {
                    if ($seen[$id] -and (Compare-WinstVersion -A $seen[$id] -B $version) -ne 0) {
                        $result.Error = ('套件版本冲突：「{0}」同时指定了 {1} 和 {2}，请只保留一个版本。' -f $id, $seen[$id], $version)
                        return $result
                    }
                    $seen[$id] = $version
                }
                continue
            }
            $seen[$id] = $version
            if (-not $CountOnly) {
                $entries.Add([ordered]@{ Id = $id; Version = $version })
            }
        }
    } catch {
        $result.Error = ('读取清单失败：{0}' -f $_.Exception.Message)
        return $result
    }
    $result.Count = $seen.Count

    if ($CountOnly) { $result.Ok = $true; return $result }
    $result.Entries = @($entries.ToArray())
    $result.CommentLines = @($comments.ToArray())
    $result.BadLines = @($bad.ToArray())
    $result.Ok = $true
    return $result
}
