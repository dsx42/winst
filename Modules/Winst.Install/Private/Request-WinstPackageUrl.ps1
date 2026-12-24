#Requires -Version 5.1

function Request-WinstPackageUrl {
    <#
    .SYNOPSIS
        检查服务已有的地址或用户粘贴的直链。只在本次取包的局部变量里保留明文。
    #>
    param($File, [string]$Id, [hashtable]$Session, [string]$ProxyUrl, [Diagnostics.Stopwatch]$Timer)

    $landing = Get-EntryString $File 'url'
    $page = Get-EntryString $File 'pageUrl'
    $name = Get-EntryString $File 'sourceFileName'
    if (-not $name -or -not $page) { throw '中转页缺少来源文件名或列表页，请刷新软件源' }
    while ($true) {
        if ($Session.Interactive -and -not $Session.Url) {
            if (-not $Session.Opened) {
                Assert-WinstHttpUrl -Url $landing -Label '中转页'
                if (-not (Test-WinstArgumentSafe $landing)) { throw '中转页地址包含非法字符' }
                try {
                    Start-Process -FilePath $landing -ErrorAction Stop
                    Write-Host '    已在浏览器中打开下载页。'
                } catch [Management.Automation.PipelineStoppedException] { throw }
                catch {
                    Write-Host ('    无法启动默认浏览器（{0}），请手动打开中转页 {1}' -f $_.Exception.Message, $landing) -ForegroundColor Yellow
                }
                Write-Host '    请完成网站验证，右键单击下载按钮，选择“复制链接”。'
                $Session.Opened = $true
            }
            $answer = Read-WinstAnswerText -Prompt '    请粘贴下载直链并按回车' -Raw
            if ($null -eq $answer) {
                return @{ Ok = $false; FailureKind = 'Other'; Error = '输入已结束或当前终端无法读取下载直链。' }
            }
            if ([string]::IsNullOrWhiteSpace($answer)) { continue }
            $Session.Url = $answer
        }

        if ($Session.Interactive) { Write-Host '    正在检查下载链接……' -ForegroundColor Gray }
        $Timer.Restart()
        $probe = Test-WinstPastedUrl -Url $Session.Url -PageUrl $page -LandingUrl $landing -FileName $name -ProxyUrl $ProxyUrl
        if ($probe.Ok) { return $probe }
        if ($probe.FailureKind -ne 'Input' -and $probe['StatusCode'] -notin $Session.RejectedCodes) { return $probe }
        if (-not $Session.Interactive) {
            return @{ Ok = $false; FailureKind = 'Other'
                Error = ('{0}。需要交互下载，请在终端执行 winst download {1}。' -f $probe.Error, $Id) }
        }
        Write-Host ('    {0}。请检查链接和代理，重新复制直链。' -f $probe.Error) -ForegroundColor Yellow
        $Session.Url = ''
    }
}
