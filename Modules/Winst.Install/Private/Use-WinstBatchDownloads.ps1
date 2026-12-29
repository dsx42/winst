#Requires -Version 5.1

function Use-WinstBatchDownloads {
    <#
    .SYNOPSIS
        多个目标引用同一文件时，按本批已发布的身份与实测摘要复用，避免按包取版或 always 重复下载。
    #>
    param([hashtable]$Context, $Plan, $Plans, [string]$SourceName, $PrevEntry)

    $batch = Get-WinstState -Name WinstDownloadBatch
    if (-not $batch -or -not $batch.Started -or -not $batch.Published.Count -or -not $PrevEntry) { return }
    if (-not $SourceName) { $SourceName = Get-EntryString $Plan 'manifestOrigin' }
    foreach ($file in $Plans) {
        if (-not $file.NeedDownload -or $file.ValidationError -or -not $file.IndexHash) { continue }
        $meta = Get-WinstFileMeta -Entry $PrevEntry -FileName $file.Name
        if ($meta.ManifestOrigin -cne $file.ManifestOrigin -or $meta.Url -cne $file.Url -or
                $meta.SourceVersion -cne $file.FileVersion -or $meta.ThenPasteUrl -ne (Get-EntryBool $file.Decl 'thenPasteUrl')) { continue }

        $hash = [string]$file.ExpectedHash
        if (-not $hash) { $hash = $meta.ExpectedHash }
        $key = Get-WinstBatchFileKey -Context $Context -Plan $Plan -FilePlan $file -SourceName $SourceName -Hash $hash
        if ($batch.Published[$key] -ine $file.IndexHash) { continue }

        # 新鲜度分支可能在校验判定之前返回。摘要声明不可用或已变化时，交回原取包流程。
        if (-not $file.ExpectedHash) {
            if ((Get-EntryString $file.Decl 'hashFile') -and
                    $null -eq (Get-WinstPageDownloadHeaders -Context $Context -Plan $Plan -SourceName $SourceName -Id $Plan.id -Index $file.FileIndex -Url $file.Url)) { continue }
            $expected = Get-WinstExpectedHash -Context $Context -FileName $file.Name -FileDecl $file.Decl -IgnoreCachedHash
            if (-not $expected.Ok -or $hash -ine $expected.Hash) { continue }
        }
        # 重新取得包锁后，不能只凭内存里的下载结论覆盖磁盘上另一项操作的结果。
        if ((Get-WinstPackageFileHash -Path $file.Target) -ine $file.IndexHash) { continue }
        $file.NeedDownload = $false
        $file.Reason = '本批已校验并登记到缓存'
        $file.CheckedAt = ''
    }
}
