#Requires -Version 5.1

function Resolve-WinstInstallerMainProgram {
    <#
    .SYNOPSIS
        用安装后的产品图标、实际强杀路径与应用登记确认主程序。证据不足或冲突返回空串。
    .DESCRIPTION
        只定位入口，由启动方统一核验文件和重解析点。进程列表包括助手和服务，不能按顺序选取。
    #>
    param($Plan, [string]$InstallDir, [string[]]$KilledPaths, [object[]]$PreviousEntries)

    if (-not $KilledPaths -or (Get-EntryBool -Entry (Get-EntryValue -Entry $Plan -Key 'install') -Key 'appx') -or
        (Get-EntryString -Entry (Get-EntryValue -Entry $Plan -Key 'detect') -Key 'method') -eq 'appx') { return '' }

    $status = @{}
    $entries = @(Get-WinstRegistryEntriesForPlan -Plan $Plan -InstallDir $InstallDir -Status $status)
    if (-not $status.Ok) { throw $status.Error }
    if (-not $entries.Count) { return '' }

    # 名称规则命中不同产品时不猜。仅在版本都可比较时剔除旧版，保留同版本的全部记录。
    $product = Get-WinstProductNameKey -DisplayName (Get-EntryString -Entry $entries[0] -Key 'DisplayName')
    if ($entries.Count -gt 1) {
        foreach ($entry in $entries) {
            if ((Get-WinstProductNameKey -DisplayName (Get-EntryString -Entry $entry -Key 'DisplayName')) -ine $product) { return '' }
        }
        $versions = @(Get-WinstRegistryVersionEntries -Plan $Plan -NameMatches $entries -Status $status)
        if ($versions.Count -eq $entries.Count) {
            $latest = $versions[0].CompareVersion
            foreach ($item in $versions) {
                if ((Compare-WinstVersion -A $item.CompareVersion -B $latest) -gt 0) { $latest = $item.CompareVersion }
            }
            $entries = @(foreach ($item in $versions) {
                if ((Compare-WinstVersion -A $item.CompareVersion -B $latest) -eq 0) { $item.Entry }
            })
        }
    }

    $main = ''
    $hasLocation = $false
    foreach ($entry in $entries) {
        $icon = Get-WinstRegistryIconProgram -Entry $entry
        if (-not $icon) { continue }
        if ($main -and $main -ine $icon) { return '' }
        $main = $icon
        # 安装目录可能由图标反推，只有显式登记的目录能作为额外依据。
        $location = ConvertTo-WinstDirPath -Text (Get-EntryString -Entry $entry -Key 'InstallLocation')
        if ($location) {
            if ($location -notmatch '^[a-z]:[\\/].+' -or -not (Test-WinstPathUnderRoot -Path $main -Root $location)) { return '' }
            $hasLocation = $true
        }
    }
    if (-not $main -or -not (Test-WinstPathUnderRoot -Path $main -Root $InstallDir)) { return '' }

    $name = [IO.Path]::GetFileName($main)
    $registered = @(Get-WinstRegisteredAppPaths -Name $name)
    foreach ($path in $registered) {
        if ($path -ine $main) { return '' }
    }
    if ($KilledPaths -contains $main) { return $main }
    if (-not $hasLocation) { return '' }
    if ($registered.Count) { return $main }

    # 版本目录变化时，旧记录的图标必须指向实际被强杀的同产品、同名程序。
    foreach ($old in $PreviousEntries) {
        if (-not $product -or (Get-WinstProductNameKey -DisplayName (Get-EntryString -Entry $old -Key 'DisplayName')) -ine $product) { continue }
        $oldIcon = Get-WinstRegistryIconProgram -Entry $old
        if ($oldIcon -and $KilledPaths -contains $oldIcon -and [IO.Path]::GetFileName($oldIcon) -ieq $name) { return $main }
    }
    return ''
}
