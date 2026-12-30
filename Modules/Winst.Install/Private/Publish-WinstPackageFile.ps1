#Requires -Version 5.1

function Publish-WinstPackageFile {
    <#
    .SYNOPSIS
        校验下载文件，保留完成记录，移动成功后交给调用方登记缓存。
    #>
    param($Context, $FilePlan, $Plan, [string]$SourceName, $Download, $Expected,
        [string]$DestDir, [switch]$Recover, [switch]$Offline, [switch]$CheckOnly, [switch]$StageOnly, $ExpectedSize)

    $name = $FilePlan['Name']
    $target = $FilePlan['Target']
    # 发布使用解析声明中的地址，临时直链只交给下载引擎。
    $url = Get-EntryString $FilePlan['Decl'] 'url'
    $path = $Download.Path
    Assert-WinstSafeWritePath -Path $path
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw ('找不到下载文件：' + $path) }
    if ([IO.Path]::GetExtension($target) -ieq '.exe' -and [IO.Path]::GetExtension($path) -ine '.exe') {
        return @{ Ok = $false; Network = $false; Action = 'Redownload'; Error = ('无法将 {0} 改名为 {1}，文件已保留。' -f (Split-Path -Leaf $path), $name) }
    }

    if (Get-EntryBool $FilePlan.Decl 'thenPasteUrl') {
        # 预检和传输间直链可能失效，禁止把验证页或不完整的文件发布到缓存。
        $actual = Split-Path -Leaf $path
        if ($actual -ine $name -and $actual -ine (Get-EntryString $FilePlan.Decl 'sourceFileName')) {
            if (-not $Recover) { $null = Reject-WinstPackageDownload -Download $Download -DestDir $DestDir }
            return @{ Ok = $false; Network = $false; Action = 'Redownload'; Error = ('下载文件名与所选文件 {0} 不符。' -f $name) }
        }
        $stream = [IO.File]::OpenRead($path)
        try {
            $buffer = New-Object byte[] 4096
            $count = $stream.Read($buffer, 0, $buffer.Length)
            $prefix = [Text.Encoding]::UTF8.GetString($buffer, 0, $count)
            $invalidSize = -not $count -or ($null -ne $ExpectedSize -and $stream.Length -ne $ExpectedSize)
        } finally { $stream.Dispose() }
        if ($invalidSize -or (Test-WinstHtmlResponse -Prefix $prefix)) {
            if ($Recover -and $Download['NeedsHash']) {
                return @{ Ok = $false; Network = $false; Action = 'Continue'; Error = ('{0} 未下载完成。' -f $name) }
            }
            if (-not $Recover) { $null = Reject-WinstPackageDownload -Download $Download -DestDir $DestDir }
            return @{ Ok = $false; Network = $false; Action = 'Redownload'
                Error = ('{0} 的直链返回了空文件、长度不符的文件或 HTML 页面。' -f $name) }
        }
    }
    $check = Test-WinstFileIntegrity -FilePath $path -Expected $Expected
    $record = $Download['Record']
    $verified = Get-EntryString $record 'verified'
    if (-not $check.Ok -or ($verified -and $verified -ine $check.IndexHash)) {
        $reason = $check.Error
        if (-not $reason) { $reason = '文件与下载完成时的摘要不一致' }
        if ($Recover -and $Download['NeedsHash']) {
            return @{ Ok = $false; Network = $false; Action = 'Continue'; Error = ('{0} 未下载完成。' -f $name) }
        }
        if (-not $Recover) {
            $path = Reject-WinstPackageDownload -Download $Download -DestDir $DestDir
            # 服务任务保留原文件，本地下载将整个工作目录移到失败目录。
            if (-not $record) { $path = Join-WinstPath $path (Split-Path -Leaf $Download.Path) }
            # 只有本次下载实测出了与来源不符的摘要，才允许从头再取一次。
            if (-not $check.Ok -and $check.ExpectedHash -and $check.ActualHash) {
                return @{ Ok = $false; Network = $false; Action = 'Redownload'; Error = $reason
                    Mismatch = $check; Path = $path }
            }
        }
        return @{ Ok = $false; Network = $false; Action = 'Redownload'; Error = ('{0} 校验失败：{1}。文件保留在 {2}' -f $name, $reason, $path) }
    }
    if ($CheckOnly) { return @{ Ok = $true } }
    if (-not $record) {
        $record = @{ mode = 'local'; workId = (Split-Path -Leaf $Download.WorkDir); version = (Get-EntryString $FilePlan.Decl 'version')
            urlFingerprint = (Get-WinstDownloadFingerprint -Text $url); hash = $Expected.Hash; sourceName = $SourceName; packageVersion = [string]$Plan.version }
    }
    if (Get-EntryBool $FilePlan['Decl'] 'thenPasteUrl') { $record['thenPasteUrl'] = $true }
    if (-not $verified) {
        $record['actualName'] = Split-Path -Leaf $path
        $record['verified'] = $check.IndexHash
        if ($Expected.HashFile) {
            $record['hashFile'] = $Expected.HashFile
            $record['hashFrom'] = $Expected.HashFrom
            $record['checksumFingerprint'] = Get-WinstChecksumDeclarationFingerprint -FileName $name -HashFile $Expected.HashFile `
                -HashFrom $Expected.HashFrom -FileUrl $url -FileVersion $FilePlan.FileVersion
        }
        Set-WinstDownloadTaskRecord -DestDir $DestDir -FileName $name -Record $record
    }
    $Download['FileName'] = $name
    $Download['Record'] = $record
    # 前置取包只保留已校验的完成记录，执行时按原顺序处理取版附件、移动和登记。
    if ($StageOnly) { return @{ Ok = $true; Download = $Download } }
    if (-not $Download['InPlace']) {
        try {
            Assert-WinstSafeWritePath -Path $target
            if (Test-Path -LiteralPath $target -PathType Container) { throw '目标位置已有同名目录' }
            # 5.1 的 Move-Item -Force 会先删除旧文件，源文件被占用时会丢失旧包。
            if (-not [Winst.AtomicFile]::MoveFileEx($path, $target, 1)) {
                $code = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw (New-Object ComponentModel.Win32Exception $code)
            }
        } catch {
            return @{ Ok = $false; Network = $false; Action = 'Move'
                Error = ('{0} 已下完，移动失败：{1}。文件保留在 {2}' -f $name, $_.Exception.Message, $path) }
        }
    }
    if ($FilePlan['Url'] -cne $url) {
        $FilePlan['CheckedAt'] = ''
        $FilePlan['ValidatorETag'] = ''
        $FilePlan['ValidatorLastModified'] = ''
    }
    if (-not $Offline -and -not $FilePlan['CheckedAt']) {
        Set-WinstFilePlanValidators -Plan $FilePlan -Context $Context -Uri $url -RequireFields
    }
    $FilePlan['Url'] = $url
    Set-WinstFilePlanIntegrityFromCheck -FilePlan $FilePlan -Check $check
    return @{ Ok = $true; Download = $Download }
}
