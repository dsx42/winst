#Requires -Version 5.1

function Invoke-WinstPackageDownload {
    <#
    .SYNOPSIS
        尝试下载一次。优先使用本机服务，服务未接单时可独立运行 CLI，缺少 CLI 时允许引导下载。
    #>
    param([hashtable]$Context, [string]$Url, [string]$DestDir, [string]$FileName,
        [hashtable]$Headers, [string]$ProxyUrl, [string]$Version, [string]$SourceName, [string]$PackageVersion, [string]$ExpectedHash,
        [switch]$Restart, [switch]$Bootstrap, [string]$SizeText = '大小未知', [switch]$Quiet,
        [scriptblock]$OnProgress, $PastedFile)

    $uri = $null
    if (-not [Uri]::TryCreate($Url, [UriKind]::Absolute, [ref]$uri) -or
        $uri.Scheme -notin @('http', 'https', 'ftp', 'magnet') -or -not (Test-WinstArgumentSafe -Value $Url)) {
        return @{ Ok = $false; FailureKind = 'Other'; Error = '下载地址不合法' }
    }
    if (-not (Test-WinstSafePathSegment -Name $FileName) -or $FileName -in @('.tasks', '.local')) {
        return @{ Ok = $false; FailureKind = 'Other'; Error = ('下载文件名无效或与暂存目录冲突：' + $FileName) }
    }
    if (-not $Headers) { $Headers = @{} }
    try {
        Assert-WinstSafeWritePath -Path $DestDir -Directory
        $failedDir = Join-Path (Join-Path (Join-Path $DestDir '.local') $FileName) 'failed'
        Clear-WinstInstallDir -Dir $failedDir -AllowedRoot $DestDir -Strict
        $service = Invoke-WinstFluxServiceDownload -Url $Url -DestDir $DestDir -FileName $FileName `
            -Headers $Headers -ProxyUrl $ProxyUrl -Version $Version -ExpectedHash $ExpectedHash -Restart:$Restart `
            -SourceName $SourceName -PackageVersion $PackageVersion -Config $Context.Config -SizeText $SizeText -Quiet:$Quiet `
            -OnProgress $OnProgress -LandingUrl (Get-EntryString $PastedFile 'url')
        if (-not $service['FallbackReason']) { return $service }

        $exe = Get-WinstEngineExe -Context $Context -Id (Get-WinstDownloadEngineId)
        if (-not $exe -and -not $Bootstrap) {
            return @{ Ok = $false; FailureKind = 'MissingEngine'; Error = '缺少 FluxDown CLI' }
        }
        if (-not $exe -and $uri.Scheme -eq 'magnet') {
            throw 'HTTP 引导下载仅支持 HTTP、HTTPS 和 FTP 地址。下载 magnet 地址需要可用的 FluxDown 服务或 CLI。'
        }
        $workDir = Join-WinstPath $DestDir ([guid]::NewGuid().ToString('N'))
        Assert-WinstSafeWritePath -Path $workDir -Directory
        $null = New-Item -ItemType Directory -Path $workDir -ErrorAction Stop
        if ($exe) {
            $mode = 'FluxDown 独立 CLI（{0}）' -f $service.FallbackReason
            Write-WinstDownloadStart $FileName $SizeText $mode -Quiet:$Quiet
            $result = Invoke-WinstFluxDownDownload -Exe $exe -Url $Url -WorkDir $workDir -FileName $FileName -Headers $Headers -ProxyUrl $ProxyUrl -OnProgress $OnProgress
        } else {
            Write-WinstDownloadStart $FileName $SizeText 'HTTP 引导下载' -Quiet:$Quiet
            $target = Join-WinstPath $workDir $FileName
            $result = Save-WinstFileWithHttp -Uri $Url -OutFile $target -Headers $Headers -ProxyUrl $ProxyUrl -OnProgress $OnProgress -PastedFile $PastedFile
            if ($result.Ok) { $result.Path = $target }
            elseif ($PastedFile -and $result.FailureKind -notin @('Disk','Input')) {
                # WebException 可能包含完整请求地址。由上层按状态码给出重试提示。
                $result.Error = switch ($result.FailureKind) {
                    'Connect'     { '无法连接文件服务器' }
                    'Interrupted' { '接收文件时断流' }
                    default       { '引导下载失败，请检查直链和代理设置' }
                }
            }
        }
        $result.WorkDir = $workDir
        $result.FailedDir = $failedDir
        if (-not $result.Ok) {
            $retained = Reject-WinstPackageDownload -Download $result -DestDir $DestDir
            $result.Error = '{0}，下载文件保留在 {1}' -f $result.Error, $retained
        }
        return $result
    } catch {
        return @{ Ok = $false; FailureKind = 'Other'; Error = $_.Exception.Message }
    }
}
