#Requires -Version 5.1

function New-WinstCatalogAppPlan {
    <#
    .SYNOPSIS
        校验一个清单条目，解析来源并生成解析锁记录。
    .DESCRIPTION
        覆盖七个阶段：① 下载 ② 解压/安装 ③ 复制/移动 ④ 设置环境变量
        ⑤ 执行预定义命令 ⑥ 检测版本号 ⑦ 卸载操作。{version} 展开为具体版本，
        {installDir} 与 %VAR% 保留符号（安装时按本机 installRoot 展开）。
        本函数只做编排：各阶段由 New-WinstPlan* 按类型生成片段后在这里组装。
    #>
    param(
        [string]$ManifestOrigin,
        $Entry,
        [hashtable]$Context
    )

    $kind = ''
    try {
        $Entry = ConvertTo-WinstManifestEntry -Entry $Entry
        $kind = [string]$Entry['source']['kind']
        $packageVersionSpec = Get-WinstPackageVersionSpec -Source $Entry['source']
    }
    catch {
        $failure = New-SourceResolveResult -Kind $kind
        $failure.Error = $_.Exception.Message
        return (New-WinstPlanBase -ManifestOrigin $ManifestOrigin -Entry $Entry -Resolve $failure)
    }

    $resolve = Resolve-WinstNormalizedAppSource -Context $Context -Entry $Entry

    $plan = New-WinstPlanBase -ManifestOrigin $ManifestOrigin -Entry $Entry -Resolve $resolve
    if ($plan.error) { return $plan }

    $versionState = Resolve-WinstPlanVersion -Plan $plan -Entry $Entry -Context $Context -Notes $plan.notes -PackageVersionSpec $packageVersionSpec
    if ($versionState.Error) { return $plan }
    $plan = Complete-WinstInstallPlan -Plan $plan -Entry $Entry -Version $versionState.Version -Notes $versionState.Notes
    if (-not $plan.ok) { return $plan }

    # 同一来源改为普通地址或手动取址时不能继续发送旧会话头。
    $key = $Context.PkgDir, $ManifestOrigin, $plan['id'] -join [char]0
    $sessions = Get-WinstState -Name WinstPageDownloadHeaders
    $sessions.Remove($key)
    if ($kind -eq 'page') {
        $headers = $resolve['Headers']
        $plan['download']['browser'] = ($null -ne $headers)
        if ($null -ne $headers) {
            $records = @(for ($i = 0; $i -lt $headers.Count; $i++) {
                @{ Url = $plan.download.files[$i].url; Headers = $headers[$i] }
            })
            $sessions[$key] = $records
        }
    }
    if ($plan['versionFromPackage']) {
        Set-WinstPlanRemoteFresh -Plan $plan -Context $Context
    }
    return $plan
}
