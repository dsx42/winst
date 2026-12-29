#Requires -Version 5.1

function Get-WinstBatchFileKey {
    param($Context, $Plan, $FilePlan, [string]$SourceName, [string]$Hash)

    return $Context.PkgDir, $Plan.id, $SourceName, $Plan.version, (Get-EntryString $FilePlan.Decl 'version'),
        $FilePlan.Name, (Get-EntryString $FilePlan.Decl 'sourceFileName'), (Get-EntryBool $FilePlan.Decl 'thenPasteUrl'),
        $FilePlan.Url, $Hash.ToLowerInvariant() -join [char]0
}

function Add-WinstDownloadPlan {
    # 调用方已完成版本决策并持有包锁。先检查整项，避免为必定失败的附件提前收集主包直链。
    param($Context, $Info, [string]$SourceName, [switch]$RequireCurrent, [switch]$Bootstrap)

    $batch = Get-WinstState -Name WinstDownloadBatch
    $files = New-WinstOrdinalDictionary
    $result = @{ Ok = $true; Network = $false; Error = ''; NeedDownload = $false; NeedEngine = $false; MainKey = ''; Files = $files }
    if (-not $batch -or $batch.Started) { return $result }
    if (-not $SourceName) { $SourceName = Get-EntryString $Info.Plan 'manifestOrigin' }
    $dir = Join-WinstPath $Info.PkgDir 'winst-download'
    $records = Get-WinstDownloadTaskRecords -DestDir $dir
    $main = $null
    foreach ($file in $Info.Plans) {
        $transfer = Get-WinstPackageTransfer -Context $Context -Plan $Info.Plan -FilePlan $file `
            -SourceName $SourceName -Records $records -DestDir $dir
        if (-not $transfer.Ok) { return $transfer }
        $hash = $file.ExpectedHash
        if ($transfer.NeedDownload) {
            $result.NeedDownload = $true
            if ($transfer.NeedEngine) { $result.NeedEngine = $true }
            $headers = Get-WinstPageDownloadHeaders -Context $Context -Plan $Info.Plan -SourceName $SourceName `
                -Id $Info.Id -Index $file.FileIndex -Url $file.Url
            if ($null -ne $headers) {
                $expected = Get-WinstExpectedHash -Context $Context -FileName $file.Name -FileDecl $file.Decl -IgnoreCachedHash
                if (-not $expected.Ok) { return $expected }
                $hash = $expected.Hash
            } else {
                # 仅供本批统计。会话失效时，正式取址后再按新声明读取摘要。
                $hash = ''
            }
        }
        $paste = (Get-EntryBool $file.Decl 'thenPasteUrl') -and -not $file['KeepCachedMain']
        if ($paste -and -not $transfer.NeedDownload -and $records.Contains($file.Name)) {
            $hash = Get-EntryString $records[$file.Name] 'hash'
        }
        $key = Get-WinstBatchFileKey -Context $Context -Plan $Info.Plan -FilePlan $file -SourceName $SourceName -Hash $hash
        $files[$key] = @{ Id = $Info.Id; Name = $file.Name; NeedDownload = $transfer.NeedDownload }
        # 同一批更早的目标可能替换当前命中的缓存。待目标全部准备完毕再判断是否要收集直链。
        if ($paste) {
            $main = $transfer
            $result.MainKey = $key
            if ($main.ResumeUrl -and (Get-EntryString $records[$file.Name] 'hash') -ine $hash) {
                $main.ResumeUrl = ''
            }
        }
    }
    if ($main) {
        $file = $Info.Plans[0]
        $key = $result.MainKey
        if (-not $batch.Sessions.Contains($key)) {
            $batch.Sessions[$key] = @{
                Installing = Get-WinstState -Name WinstInstallingAppIds
                Plan = $Info.Plan; Id = $Info.Id; DisplayName = $Info.DisplayName; SourceName = $SourceName
                File = $file.Decl; Name = $file.Name; RequireCurrent = $RequireCurrent; Bootstrap = $Bootstrap
                RecordKey = Get-WinstDownloadTaskKey -Record $records[$file.Name]
                Deferred = $false; Url = $main.ResumeUrl; TaskKey = $main.TaskKey; Retry = @{ Attempts = 0 }
                Failure = $null; UserAgent = ''; Proxy = ''; Size = $null
            }
        } else {
            $session = $batch.Sessions[$key]
            if ($RequireCurrent) { $session.RequireCurrent = $true }
            if ($Bootstrap) { $session.Bootstrap = $true }
        }
    }
    return $result
}
