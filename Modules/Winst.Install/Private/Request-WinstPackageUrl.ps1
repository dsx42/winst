#Requires -Version 5.1

function Open-WinstPackagePage {
    param([string]$Landing)

    try {
        Start-Process -FilePath $Landing -ErrorAction Stop
        Write-Host '    已在默认浏览器中打开下载页。'
    } catch [Management.Automation.PipelineStoppedException] { throw }
    catch {
        Write-Host ('    无法启动默认浏览器（{0}），请手动打开中转页 {1}' -f $_.Exception.Message, $Landing) -ForegroundColor Yellow
    }
    Write-Host '    请完成网站验证，复制下载按钮的完整链接。'
}

function Request-WinstPackageUrl {
    # 仅在收集阶段读取输入。已有服务任务先单独预检，直链无效才加入粘贴列表。
    param($Context, $Session, [switch]$AllowInput)

    $landing = Get-EntryString $Session.File 'url'
    $page = Get-EntryString $Session.File 'pageUrl'
    $name = Get-EntryString $Session.File 'sourceFileName'
    if (-not $name -or -not $page) { throw '中转页缺少来源文件名或列表页，请刷新软件源' }
    Assert-WinstHttpUrl -Url $landing -Label '中转页'
    if (-not (Test-WinstArgumentSafe $landing)) { throw '中转页地址包含非法字符' }
    $Session.UserAgent = Get-WinstBrowserUserAgent -Uri $landing
    $proxies = @(Get-WinstProxyAttempts -Context $Context -Download)
    $opened = $false
    while ($true) {
        if (-not $Session.Url) {
            if (-not $AllowInput) { return @{ Ok = $false; NeedInput = $true } }
            if (-not $opened) {
                Open-WinstPackagePage -Landing $landing
                $opened = $true
            }
            $answer = Read-WinstAnswerText -Prompt '    请粘贴下载直链并按回车，输入 s 跳过当前项' -Raw
            if ($null -eq $answer) {
                return @{ Ok = $false; Network = $false; EndInput = $true; Error = '输入已结束或当前终端无法读取下载直链。' }
            }
            if ([string]::IsNullOrWhiteSpace($answer)) { continue }
            if ($answer.Trim() -in @('s','skip')) {
                return @{ Ok = $false; Network = $false; Cancelled = $true; Error = '已跳过当前项。' }
            }
            $Session.Url = $answer
        }
        Write-Host '    正在检查下载链接……' -ForegroundColor Gray
        $Session.Proxy = $proxies[[Math]::Min([int]$Session.Retry.Attempts, $proxies.Count - 1)]
        $probe = Test-WinstPastedUrl -Url $Session.Url -PageUrl $page -LandingUrl $landing -FileName $name `
            -ProxyUrl $Session.Proxy -UserAgent $Session.UserAgent
        if ($probe.Ok) {
            $Session.Size = $probe.Size
            return @{ Ok = $true }
        }
        if ($probe.FailureKind -eq 'Input' -or $probe['StatusCode'] -in @(400,401,403,404,410)) {
            $Session.Url = ''
            Write-Host ('    {0}。请检查链接和代理，重新复制直链。' -f $probe.Error) -ForegroundColor Yellow
            continue
        }
        if (-not (Wait-WinstDownloadRetry -Retry $Session.Retry -Kind $probe.FailureKind -Reason $probe.Error -Next '重试链接检查')) {
            return @{ Ok = $false; Network = $true; Error = $probe.Error }
        }
    }
}
