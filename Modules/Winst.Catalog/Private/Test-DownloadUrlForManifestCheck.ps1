#Requires -Version 5.1

function Test-DownloadUrlForManifestCheck {
    <#
    .SYNOPSIS
        校验解析出的下载地址是否真的可以下载，用于帮助发现软件源（清单）里的错误。
    .DESCRIPTION
        由 winst 自行拼出（模板）或从页面提取的地址都可能因清单写错而失效，故做一次 HEAD 探测。
        仅 404 / 410 判定为「地址不存在」并据此报错（提示检查清单）；网络失败、服务器不支持 HEAD
        等一律视为「无法判断」，只提示不报错，避免误伤。站点的人机校验（Cloudflare 挑战）单独成 'blocked'
        一态：它对非浏览器客户端回的就是 404，但文件是好的（JetBrains 的中国 CDN 即如此）。

        有浏览器会话时传递实际请求头，其余情况由网络模块按目标地址选取浏览器标识。
    .OUTPUTS
        'ok' / 'missing' / 'blocked' / 'unknown' / 'skipped'
    #>
    param(
        [hashtable]$Context,
        [string]$Url,
        [bool]$Skip,
        [hashtable]$Headers
    )

    if ($Skip) { return 'skipped' }

    $probe = Get-WinstRemoteFileProbe -Uri $Url -Context $Context -Headers $Headers
    return $probe.State
}
