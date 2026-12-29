#Requires -Version 5.1

function Add-WinstInstallEngines {
    <#
    .SYNOPSIS
        按实际取包、取版和落位步骤纳入本批需要的引擎。
    .OUTPUTS
        返回本次需要的各引擎的下载计划。
    #>
    param([hashtable]$Context, $Info, $Planned, [switch]$CompanionOnly)

    $downloadId = Get-WinstDownloadEngineId
    if ($Planned.NeedDownload -and $Info.Id -cne $downloadId) {
        $installed = [bool](Get-WinstEngineExe -Context $Context -Id $downloadId)
        # 仅恢复已接单的桌面任务时，不需要为它另行安装 CLI。
        if ($installed -or $Planned.NeedEngine) {
            Add-WinstToolDownload -Context $Context -Id $downloadId -Installed:$installed
        }
    }

    $extractId = Get-WinstExtractEngineId
    if ($Info.Id -ceq $extractId) { return }
    $needsExtract = $false
    if (-not $Info.IsDownloadType) {
        $method = Get-EntryString -Entry $Info.Install -Key 'method'
        if ($method -eq 'installer') {
            $needsExtract = -not $CompanionOnly -and (Get-EntryString -Entry $Info.Install -Key 'installerExe').Trim()
        } elseif ($method -eq 'portable' -and -not $CompanionOnly) {
            $needsExtract = $true
        } else {
            for ($i = 1; $i -lt $Info.Plans.Count; $i++) {
                $file = $Info.Plans[$i]
                if ($CompanionOnly -and $Info.CompanionNames -notcontains $file.Name) { continue }
                if (Get-EntryBool -Entry $file.Decl -Key 'extract') { $needsExtract = $true; break }
            }
        }
    }
    # 包内结构取版即使仅下载也可能需要 7-Zip；已有可用程序时直接读取。
    $readArchive = (Get-EntryValue -Entry $Info.Plan -Key 'packageVersion') -and
        ($Info.Plans[0].NeedDownload -or -not (Get-EntryString -Entry $Info.PrevEntry -Key 'version'))
    if ($needsExtract -or $readArchive) {
        $installed = [bool](Get-WinstEngineExe -Context $Context -Id $extractId)
        if ($needsExtract -or -not $installed) {
            Add-WinstToolDownload -Context $Context -Id $extractId -Installed:$installed
        }
    }
}
