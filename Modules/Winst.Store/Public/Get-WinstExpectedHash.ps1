#Requires -Version 5.1

function Get-WinstExpectedHash {
    <#
    .SYNOPSIS
        取某个文件「应该」有的摘要：files[].hash 字面值，或 hashFile + hashFrom 从官方校验文件里取。
        算法由摘要长度决定（32 = MD5 / 40 = SHA1 / 64 = SHA256 / 128 = SHA512）。
    .OUTPUTS
        @{ Ok; Hash; Algorithm; Label; Skipped; Error; Network; HashFile; HashFrom; Refresh }
    .DESCRIPTION
        Skipped 表示未声明校验。Ok 为假时，Refresh 为真表示须先恢复浏览器会话，其余情况见 Error。
    #>
    param(
        [hashtable]$Context,
        [Parameter(Mandatory = $true)][string]$FileName,
        $FileDecl,
        [switch]$Offline,
        $CachedMeta,
        [string]$FileUrl,
        # 这个文件自己的版本（指纹的版本维度）；跟随主包版本的附加文件传空
        [string]$FileVersion,
        # files[].compare 含 checksum 时用：不吃「指纹命中复用已有远端摘要」，强制重取校验文件
        [switch]$IgnoreCachedHash,
        # 原浏览器会话已过期，只允许复用匹配的摘要，远端校验文件须等待重新取址。
        [switch]$DeferRemote
    )

    $result = @{
        Ok = $true; Hash = ''; Algorithm = ''; Label = 'sha256'; Skipped = $true; Error = ''
        HashFile = ''; HashFrom = ''; Network = $false; Refresh = $false
    }
    if ($null -eq $FileDecl) { return $result }

    $hash = (Get-EntryString -Entry $FileDecl -Key 'hash').Trim()
    $hashFile = (Get-EntryString -Entry $FileDecl -Key 'hashFile').Trim()
    if (-not $hash -and -not $hashFile) { return $result }

    if ($hash) {
        $algorithm = Get-HashAlgorithmFromDigestLength -Length $hash.Length
        if ($hash -notmatch '\A[0-9a-fA-F]+\z' -or -not $algorithm) {
            $result.Ok = $false
            $result.Skipped = $false
            $result.Error = '文件摘要必须是 32 / 40 / 64 / 128 位十六进制字符串'
            return $result
        }
        $result.Hash = $hash
        $result.Label = $algorithm
        $result.Algorithm = $algorithm
        $result.Skipped = $false
        return $result
    }

    $hashFrom = (Get-EntryString -Entry $FileDecl -Key 'hashFrom').Trim()
    if (-not $hashFrom) { $hashFrom = 'sha256sums' }
    $result.Label = $hashFrom
    $result.HashFile = $hashFile
    $result.HashFrom = $hashFrom

    # 已确认过的远端摘要同时供联网和离线安装复用，声明指纹绑定文件名、地址、版本与解析规则。
    if ($CachedMeta -and -not $IgnoreCachedHash) {
        $fingerprint = Get-WinstChecksumDeclarationFingerprint -FileName $FileName -HashFile $hashFile -HashFrom $hashFrom `
            -FileUrl $FileUrl -FileVersion $FileVersion
        $cachedHash = ([string]$CachedMeta.ExpectedHash).Trim()
        $cachedFingerprint = ([string]$CachedMeta.ChecksumFingerprint).Trim()
        $cachedHashFile = ([string]$CachedMeta.ChecksumHashFile).Trim()
        $cachedHashFrom = ([string]$CachedMeta.ChecksumHashFrom).Trim()
        if ($cachedHash -and $cachedFingerprint -and
                $cachedFingerprint -ieq $fingerprint -and
                $cachedHashFile -eq $hashFile -and $cachedHashFrom -ieq $hashFrom) {
            $algorithm = Get-HashAlgorithmFromDigestLength -Length $cachedHash.Length
            if ($cachedHash -notmatch '\A[0-9a-fA-F]+\z' -or -not $algorithm) {
                $result.Ok = $false
                $result.Skipped = $false
                $result.Error = '缓存中的期望摘要不是 32 / 40 / 64 / 128 位十六进制字符串'
                return $result
            }
            $result.Algorithm = $algorithm
            $result.Hash = $cachedHash
            $result.Skipped = $false
            return $result
        }
    }
    if ($Offline) {
        $result.Ok = $false
        $result.Skipped = $false
        $result.Error = ('严格离线模式无法验证 {0}：缓存索引没有与当前 hashFile 声明匹配的已验证校验值；请先在联网环境刷新缓存' -f $FileName)
        return $result
    }

    if ($DeferRemote) {
        $result.Ok = $false
        $result.Skipped = $false
        $result.Refresh = $true
        $result.Error = '浏览器会话已失效，将重新取址后读取校验文件'
        return $result
    }

    try {
        $compare = Get-WinstFileCompareCriteria -Text (Get-EntryString -Entry $FileDecl -Key 'compare')
        # 显式比较要求读取校验文件时，固定地址的进程缓存也可能仍是上一版。
        $text = Invoke-WinstHttpGet -Uri $hashFile -Context $Context -NoCache:($IgnoreCachedHash -or -not $compare.IsDefault)
    } catch {
        $result.Ok = $false
        $result.Skipped = $false
        $result.Network = $true
        $result.Error = ('下载校验文件失败：{0}（{1}）' -f $hashFile, $_.Exception.Message)
        return $result
    }
    $sourceFileName = Get-EntryString $FileDecl 'sourceFileName'
    if (-not $sourceFileName) { $sourceFileName = $FileName }
    $parsed = Get-HashFromChecksumFile -Text $text -FileName $sourceFileName -Rule $hashFrom
    if (-not $parsed.Ok) {
        $result.Ok = $false
        $result.Skipped = $false
        $result.Error = ('{0}（校验文件 {1}）' -f $parsed.Error, $hashFile)
        return $result
    }
    $result.Hash = [string]$parsed.Hash
    $result.Algorithm = Get-HashAlgorithmFromDigestLength -Length $result.Hash.Length
    $result.Skipped = $false
    return $result
}
