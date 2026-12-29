#Requires -Version 5.1

function Restore-WinstPackageFile {
    param($Context, $FilePlan, $Plan, [string]$SourceName, $Record, $DestDir, [switch]$Offline, [switch]$CheckOnly)

    $name = $FilePlan.Name
    if (Get-EntryBool $Record 'rejected') {
        return @{ Ok = $false; Network = $false; Action = 'Redownload'
            Error = ('{0} 上次下载未通过校验，需要重新下载。' -f $name) }
    }
    $url = Get-EntryString $FilePlan.Decl 'url'
    $different = @{ Ok = $false; Network = $false; Action = 'Redownload'; Error = ('{0} 的来源或版本已更新。' -f $name) }
    $paste = Get-EntryBool $FilePlan.Decl 'thenPasteUrl'
    if ($paste -ne (Get-EntryBool $Record 'thenPasteUrl')) { return $different }
    if ($Record['mode'] -ne 'local' -and (-not $Record.ContainsKey('sourceName') -or
            -not $Record.ContainsKey('packageVersion') -or -not $Record['urlFingerprint'])) {
        # 由原服务按任务实际地址、版本及摘要核对身份，再补写记录。
        return @{ Ok = $false; Network = $false; Action = 'Continue'; Error = ('{0} 需要连接原服务核对下载任务。' -f $name) }
    }
    $version = Get-EntryString $Record 'version'
    if ((Get-EntryString $Record 'sourceName') -cne $SourceName -or
        (Get-EntryString $Record 'packageVersion') -cne [string]$Plan.version -or
        $version -cne (Get-EntryString $FilePlan.Decl 'version')) { return $different }

    $fileVersion = ''
    $main = $FilePlan.Decl -eq $Plan.download.files[0]
    if (Get-EntryValue $FilePlan.Decl 'versionOwned' -Default $main) { $fileVersion = $version }
    $hash = Get-EntryString $Record 'hash'
    $expected = $FilePlan['ResolvedChecksum']
    if (-not $expected) {
        $meta = @{ ExpectedHash = $hash; ChecksumFingerprint = $Record['checksumFingerprint']
            ChecksumHashFile = $Record['hashFile']; ChecksumHashFrom = $Record['hashFrom'] }
        $checkHash = -not $Offline -and ($FilePlan['RequireCurrent'] -or
            ((Get-WinstFileCompareCriteria -Text ([string]$FilePlan.Compare)).Criteria -contains 'checksum'))
        $defer = -not $Offline -and (Get-EntryString $FilePlan.Decl 'hashFile') -and
            $null -eq (Get-WinstPageDownloadHeaders -Context $Context -Plan $Plan -SourceName $SourceName -Id $Plan.id -Index $FilePlan.FileIndex -Url $url)
        $expected = Get-WinstExpectedHash -Context $Context -FileName $name -FileDecl $FilePlan.Decl -Offline:$Offline `
            -CachedMeta $meta -IgnoreCachedHash:$checkHash -FileUrl $url -FileVersion $fileVersion -DeferRemote:$defer
    }
    if ($expected['Refresh']) {
        return @{ Ok = $false; Network = $false; Action = 'Refresh'; Error = $expected.Error }
    }
    if (-not $expected.Ok) {
        return @{ Ok = $false; Network = $expected.Network; Action = 'Inspect'; Error = $expected.Error }
    }
    if ($hash -ine $expected.Hash -or
        (($paste -or -not $expected.Hash) -and $Record.urlFingerprint -cne (Get-WinstDownloadFingerprint -Text $url))) {
        return $different
    }
    $candidate = Get-WinstDownloadCandidate -DestDir $DestDir -FileName $name -Record $Record -Config $Context.Config -Offline:$Offline
    $resumeUrl = ''
    if ($CheckOnly) { $resumeUrl = [string]$candidate['ResumeUrl'] }
    $candidate.Remove('ResumeUrl')
    if (-not $candidate.Ok) {
        $action = 'Continue'
        if ($Record['mode'] -eq 'local' -or $candidate['Restart']) { $action = 'Redownload' }
        if ($candidate['ServiceUnavailable']) { $action = 'Inspect' }
        return @{ Ok = $false; Action = $action; Error = ('{0} 尚未就绪：{1}' -f $name, $candidate.Error)
            Network = [bool]$candidate['ServiceUnavailable']; ResumeUrl = $resumeUrl }
    }
    $FilePlan['FileVersion'] = $fileVersion
    $result = Publish-WinstPackageFile -Context $Context -FilePlan $FilePlan -Plan $Plan -SourceName $SourceName -Download $candidate `
        -Expected $expected -DestDir $DestDir -Recover -Offline:$Offline -CheckOnly:$CheckOnly
    if ($result['Action'] -eq 'Continue') { $result['ResumeUrl'] = $resumeUrl }
    return $result
}
