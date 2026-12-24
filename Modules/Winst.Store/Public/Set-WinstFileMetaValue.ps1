#Requires -Version 5.1

function Set-WinstFileMetaValue {
    <#
    .SYNOPSIS
        写入 / 合并某个文件的记账。
    #>
    param(
        $Container,
        [string]$FileName,
        [string]$Url,
        [bool]$ThenPasteUrl,
        [string]$ManifestOrigin,
        [string]$SourceVersion,
        [string]$ETag,
        [string]$LastModified,
        $Size = $null,
        [string]$DownloadedAt,
        [string]$LastCheckedAt,
        [string]$ExpectedHash,
        [string]$ExpectedAlgorithm,
        [string]$ChecksumHashFile,
        [string]$ChecksumHashFrom,
        [string]$ChecksumFingerprint
    )

    if ($null -eq $Container -or ($Container -isnot [System.Collections.IDictionary])) { return }
    if (-not $FileName) { return }

    $key = Get-WinstFileMapKey -Map $Container -Name $FileName
    $merged = New-WinstFileMetaEntry -Item $Container[$key] -NormalizeDigest

    if ($PSBoundParameters.ContainsKey('Url') -and $Url) { $merged['url'] = $Url }
    if ($PSBoundParameters.ContainsKey('ThenPasteUrl')) {
        if ($ThenPasteUrl) { $merged['thenPasteUrl'] = $true }
        else { $merged.Remove('thenPasteUrl') }
    }
    if ($PSBoundParameters.ContainsKey('ManifestOrigin')) { $merged['manifestOrigin'] = $ManifestOrigin }
    # sourceVersion 记录的是「这个文件自己的版本」：跟随主包版本的附加文件要能显式写空，
    # 否则旧索引里继承的主包版本会一直留着（判定虽已不看它，但记录会误导排查）
    if ($PSBoundParameters.ContainsKey('SourceVersion')) { $merged['sourceVersion'] = [string]$SourceVersion }
    if ($PSBoundParameters.ContainsKey('ETag')) { $merged['etag'] = [string]$ETag }
    if ($PSBoundParameters.ContainsKey('LastModified')) { $merged['lastModified'] = [string]$LastModified }
    if ($PSBoundParameters.ContainsKey('Size') -and $null -ne $Size) { $merged['size'] = $Size }
    if ($PSBoundParameters.ContainsKey('DownloadedAt') -and $DownloadedAt) { $merged['downloadedAt'] = $DownloadedAt }
    if ($PSBoundParameters.ContainsKey('LastCheckedAt') -and $LastCheckedAt) { $merged['lastCheckedAt'] = $LastCheckedAt }
    # 校验来源字段必须作为一组覆盖（包括显式清空）：hashFile → 字面 hash → hashFile 的切换中，
    # 若空值沿用旧记录，会把新的字面摘要与旧 hashFile 指纹错误配成一组，离线时认证错文件。
    if ($PSBoundParameters.ContainsKey('ExpectedHash')) { $merged['expectedHash'] = ([string]$ExpectedHash).ToLowerInvariant() }
    if ($PSBoundParameters.ContainsKey('ExpectedAlgorithm')) { $merged['expectedAlgorithm'] = ([string]$ExpectedAlgorithm).ToUpperInvariant() }
    if ($PSBoundParameters.ContainsKey('ChecksumHashFile')) { $merged['checksumHashFile'] = [string]$ChecksumHashFile }
    if ($PSBoundParameters.ContainsKey('ChecksumHashFrom')) { $merged['checksumHashFrom'] = [string]$ChecksumHashFrom }
    if ($PSBoundParameters.ContainsKey('ChecksumFingerprint')) { $merged['checksumFingerprint'] = ([string]$ChecksumFingerprint).ToLowerInvariant() }

    $Container[$key] = $merged
}
