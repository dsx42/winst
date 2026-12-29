#Requires -Version 5.1

function Get-WinstFileCompareCriteria {
    <#
    .SYNOPSIS
        解析 files[].compare：把「用哪些判据判断远端文件是否变化」整理成有序判据集合。
    .DESCRIPTION
        缺省或 auto = 最后修改时间 + 文件大小（ETag 在不少主机上阶段性漂移，不作为默认判据）；
        也可以显式列出判据，用 `,` / `;` / `|` / 空白分隔，合法取值：
        etag、lastModified（别名 lm）、size、checksum（别名 hash / fingerprint）。
        大小写与 `-` / `_` 不敏感。无法识别的词收集到 Invalid，由调用方按 auto 处理并提示，
        与 files[].refresh 的容错口径一致（不静默丢弃，也不让整条清单解析失败）。
    .OUTPUTS
        @{ Criteria; Invalid; Text; IsDefault }
        Criteria = 归一后的判据（小写 etag / lastmodified / size / checksum）；
        Text     = 写回解析结果的规范文本（默认 `auto`，组合为 `lastModified,size` 这类写法）。
    #>
    param([string]$Text)

    $defaults = @('lastmodified', 'size')
    $result = @{ Criteria = @($defaults); Invalid = @(); Text = 'auto'; IsDefault = $true }
    $raw = $Text.Trim()
    if (-not $raw -or $raw -ieq 'auto') { return $result }

    $criteria = @()
    $invalid = @()
    foreach ($token in @([regex]::Split($raw, '[,;|\s]+'))) {
        $word = ([string]$token).Trim().ToLowerInvariant().Replace('-', '').Replace('_', '')
        if (-not $word) { continue }
        if ($word -eq 'lm') { $word = 'lastmodified' }
        if ($word -in @('hash', 'fingerprint')) { $word = 'checksum' }
        if ($word -in @('etag', 'lastmodified', 'size', 'checksum')) {
            if ($criteria -notcontains $word) { $criteria += $word }
        } elseif ($invalid -notcontains $token) {
            $invalid += $token
        }
    }

    $result.Invalid = @($invalid)
    if ($criteria.Count -eq 0) { return $result }

    $names = @()
    foreach ($one in $criteria) {
        if ($one -eq 'lastmodified') { $names += 'lastModified' } else { $names += $one }
    }
    $result.Criteria = @($criteria)
    $result.Text = ($names -join ',')
    $result.IsDefault = $false
    return $result
}
