#Requires -Version 5.1

function Invoke-WinstBootstrapDownload {
    <#
    .SYNOPSIS
        引擎及自身引导共用缓存判定和任务恢复。调用方持有对应软件的包锁。
    #>
    param([hashtable]$Context, $Plan, [string]$SourceName, [switch]$Prepare, [switch]$Quiet)

    $info = Initialize-WinstInstallContext -Context $Context -Plan $Plan -SourceName $SourceName -DownloadOnly -Quiet:$Quiet
    if ($info.Error) { return @{ Ok = $false; Error = [string]$info.Error } }
    if ($Prepare) {
        return (Add-WinstDownloadPlan -Context $Context -Info $info -SourceName $SourceName -Bootstrap)
    }
    return (Invoke-WinstPackageDownloadLoop -Context $Context -Plan $Plan -Plans $info.Plans -PkgDir $info.PkgDir `
        -Id $info.Id -DisplayName $info.DisplayName -SourceName $SourceName -PrevEntry $info.PrevEntry -Bootstrap -Quiet:$Quiet)
}
