#Requires -Version 5.1

function Remove-WinstObsoletePackages {
    <#
    .SYNOPSIS
        自动清理旧包。
    #>
    param([hashtable]$Context, [string]$Id, $Plans, [bool]$DownloadedAny)

    if (-not $DownloadedAny) { return }
    $keepNames = @()
    foreach ($filePlan in @($Plans)) { if ($filePlan['Name']) { $keepNames += [string]$filePlan['Name'] } }
    try { $prune = [bool](Get-ConfigValue -Config $Context.Config -Key 'pruneOldPackages') } catch { $prune = $true }
    if (-not $prune) { return }
    $cleanup = Remove-WinstOldPackages -Context $Context -Id $Id -KeepFiles $keepNames
    $removed = @($cleanup.Removed)
    $options = Get-WinstState -Name WinstOptions
    if ($removed.Count -gt 0 -and $options -and $options.Verbose) {
        Write-Host ('  [verbose] 已清理旧安装包: {0}' -f ($removed -join '、')) -ForegroundColor DarkGray
    }
}
