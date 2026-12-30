#Requires -Version 5.1

function Write-WinstPlanDownloadStage {
    <#
    .SYNOPSIS
        ① 下载段：每个文件的地址 / 落位 / 校验，以及安装包保存位置。
    #>
    param($Plan, [hashtable]$View, [switch]$DownloadOnly)

    $download = Get-EntryValue -Entry $Plan -Key 'download'
    $downloadLines = @()
    $fileIndex = 0
    foreach ($file in @(Get-EntryArray -Entry $download -Key 'files')) {
        $fileIndex++
        $role = '附加文件'
        if ($fileIndex -eq 1) { $role = $View.PackageNoun }
        $fileName = Get-EntryString -Entry $file -Key 'name'
        if (-not $fileName) { $fileName = '(未命名)' }
        $downloadLines += ('{0}: {1}' -f $role, $fileName)
        $url = Get-EntryString $file 'url'
        if (Get-EntryBool $file 'thenPasteUrl') {
            $downloadLines += ('中转页: {0}（下载时需粘贴直链）' -f $url)
        } else {
            $downloadLines += ('下载地址: {0}' -f $url)
        }
        $dest = Get-EntryString -Entry $file -Key 'dest'
        if ($dest -and -not $DownloadOnly -and -not $View.IsDownloadType) {
            $destFull = $dest
            if ($View.InstallDir -and -not [IO.Path]::IsPathRooted($dest)) { $destFull = Join-WinstPath $View.InstallDir $dest }
            if (Get-EntryBool -Entry $file -Key 'extract') {
                $downloadLines += ('安装后解压到: {0}' -f $destFull)
            } else {
                $downloadLines += ('安装后放到: {0}' -f $destFull)
            }
        }
        $hash = (Get-EntryString $file 'hash').Trim()
        if ($hash) {
            $algorithm = Get-HashAlgorithmFromDigestLength -Length $hash.Length
            if (-not $algorithm) { $algorithm = '未知算法' }
            $downloadLines += ('下载后校验: {0} {1}' -f $algorithm, $hash)
            continue
        }
        $hashFrom = Get-EntryString $file 'hashFrom'
        if (-not $hashFrom) { $hashFrom = 'sha256sums' }
        $verifyText = Get-FileVerifyText -File $file -HashRule (Get-WinstHashRule -Kind $hashFrom)
        if ($verifyText) { $downloadLines += $verifyText }
    }
    if ($View.PkgTarget) { $downloadLines += ('保存到: {0}' -f ($View.PkgTarget + '\')) }
    Write-ResolvedStage -Marker '①' -Label '下载' -Lines $downloadLines
}
