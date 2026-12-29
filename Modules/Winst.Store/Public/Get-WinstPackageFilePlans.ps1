#Requires -Version 5.1

function Get-WinstPackageFilePlans {
    <#
    .SYNOPSIS
        逐个文件判断「缓存里能否直接用」：能直接用就不下载；缺失、需要重取或校验不一致则重新下载。
    .DESCRIPTION
        判定顺序：
          ① 文件不存在 → 需要下载；
          ② 包内读版的主包已确认为远端当前文件且使用默认 refresh / compare 时，复用现存主包并按声明校验。
             文件自己有版本（主包取软件源提供的版本；附加文件仅有 files[].versionListUrl 独立取版时）、未显式声明
             refresh 且不要求 FreshMain 时，版本相同即复用、不同则重取。
             否则地址与索引记账（fileMeta.url）不一致 → 需要下载；同源的网页点击取址文件继续按清单判据比对。
          ③ 已声明校验（hash / hashFile）：索引里记录了该文件的摘要（同算法）时**直接比对校验码**；
             没有记录则计算一次并保存在计划里。
          ④ 未声明校验 → 按 files[].refresh 档位（缺省 auto）与 HEAD 校验器判定；
             比哪些项由 files[].compare 决定（缺省：最后修改时间 + 大小）。
        本函数供列表、检查与安装规划共用。
        各分支的细节见 Get-WinstFilePlan 与 Set-WinstFile*Decision 的说明。
        单文件判定由 Get-WinstFilePlan 承担，本函数只负责遍历与汇总。
    .OUTPUTS
        按清单顺序返回每个文件的下载决策、缓存路径、摘要和校验器。字段见 New-WinstFilePlanEntry。
    #>
    param(
        [hashtable]$Context,
        [Parameter(Mandatory = $true)]$Index,
        [Parameter(Mandatory = $true)][string]$Id,
        $Files,
        [string]$ManifestOrigin,
        [switch]$Browser,
        # 重新取址时已核对的摘要仅适用于同一份新声明中的对应文件。
        [hashtable]$ResolvedChecksums = @{},
        # 套件完整性检查只消费本地文件与匹配的校验信息。
        [switch]$Offline,
        [switch]$FreshMain,
        [switch]$RequireCurrent,
        [string]$FreshMainReason = '版本号取自主包文件信息（软件源里没有版本号），每次都重新取包',
        [string]$UnchangedMainHash
    )

    if (-not (Test-WinstSafePathSegment -Name $Id) -or (Test-WinstReservedPackageId -Id $Id)) { throw ('软件 id 不合法或使用了保留目录名：' + $Id) }
    $dir = Join-WinstPath $Context.PkgDir $Id
    $entry = $null
    if ($Index -and $Index.Contains($Id)) { $entry = $Index[$Id] }

    $options = Get-WinstState -Name WinstOptions
    $offline = ($Offline -or ($options -and $options.Offline))
    $dryRun = $options -and $options.DryRun
    $canCheckRemote = (-not $offline -and -not $dryRun)

    # 主包序号（files[] 第一条；$FreshMain 时它不沿用缓存，见上面的说明）
    $fileIndex = -1
    foreach ($file in @($Files)) {
        $fileIndex++
        Get-WinstFilePlan -Context $Context -Id $Id -File $file -ManifestOrigin $ManifestOrigin -FileIndex $fileIndex -Dir $dir -Entry $entry `
                -Offline:$offline -CanCheckRemote:$canCheckRemote -FreshMain:($FreshMain -and $fileIndex -eq 0) `
                -Browser:$Browser -ResolvedChecksum $ResolvedChecksums[$fileIndex] `
                -UnchangedMainHash $UnchangedMainHash -FreshMainReason $FreshMainReason -RequireCurrent:($RequireCurrent -and $canCheckRemote)
    }
}
