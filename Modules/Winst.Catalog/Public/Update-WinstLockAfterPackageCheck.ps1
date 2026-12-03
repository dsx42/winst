#Requires -Version 5.1

function Update-WinstLockAfterPackageCheck {
    <#
    .SYNOPSIS
        主包下载或重新比对成功后，将实际文件地址与缓存摘要写入同一条解析锁。
    #>
    param([hashtable]$Context, [string]$SourceName, $OriginalPlan, $Plan, $MainFile)

    $id = Get-EntryString -Entry $Plan -Key 'id'
    $hash = Get-EntryString -Entry $MainFile -Key 'IndexHash'
    $url = Get-EntryString -Entry $MainFile -Key 'Url'
    if (-not $SourceName -or -not $id -or -not $hash -or -not $url) { return }

    $originalDownload = Get-EntryValue -Entry $OriginalPlan -Key 'download'
    $originalFiles = Get-EntryValue -Entry $originalDownload -Key 'files'
    $resolvedAt = Get-EntryString -Entry $OriginalPlan -Key 'resolvedAt'
    $download = Copy-WinstObjectShallow -InputObject (Get-EntryValue -Entry $Plan -Key 'download')
    $files = @(Get-EntryArray -Entry $download -Key 'files')
    $main = Copy-WinstObjectShallow -InputObject $files[0]
    $main['url'] = $url
    if ($null -ne $MainFile['Size']) { $main['size'] = $MainFile['Size'] }
    $files[0] = $main
    $download['files'] = $files

    $pending = @{ Meta = $null }
    $update = {
        param($meta)
        if (-not $meta -or -not $meta.HasApps) { return }

        $changed = $false
        $apps = @(foreach ($app in $meta.Apps) {
            if ((Get-EntryString -Entry $app -Key 'id') -cne $id -or
                    -not (Get-EntryBool -Entry $app -Key 'versionFromPackage') -or
                    (Get-EntryString -Entry $app -Key 'resolvedAt') -cne $resolvedAt -or
                    -not (Test-WinstJsonValueEqual -Left (Get-EntryValue -Entry (Get-EntryValue -Entry $app -Key 'download') -Key 'files') -Right $originalFiles)) {
                $app
                continue
            }
            $copy = Copy-WinstObjectShallow -InputObject $app
            $copy['download'] = $download
            $copy['remoteFresh'] = 'unchanged'
            $copy['remoteFreshHash'] = $hash
            $changed = $true
            $copy
        })
        if (-not $changed) { return }
        $meta['Apps'] = $apps
        $pending.Meta = $meta
        return $meta
    }

    try {
        Write-ManifestMeta -PkgDir $Context.PkgDir -Name $SourceName -Update $update
    } catch {
        $reason = $_.Exception.Message
        if (-not $pending.Meta) { $null = & $update (Read-ManifestMeta -PkgDir $Context.PkgDir -Name $SourceName) }
        if (-not $pending.Meta) { return }
        $path = Get-ManifestMetaPath -PkgDir $Context.PkgDir -Name $SourceName
        (Get-WinstState -Name WinstManifestSessionMeta)[$path] = $pending.Meta
        (Get-WinstState -Name WinstManifestPersistUnavailable)[$path] = $true
        Reset-WinstCatalogCache
        Write-Host ('    提示: 安装包确认后的解析锁未能写盘，本次结果仅在当前会话生效：{0}' -f $reason) -ForegroundColor Yellow
    }
}
