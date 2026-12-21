#Requires -Version 5.1

function Get-WinstBrowserPageHtml {
    <#
    .SYNOPSIS
        用系统自带的 Microsoft Edge（无头模式）抓取页面 HTML（page 源声明 fetchWith: browser 时使用）。
    .DESCRIPTION
        与浏览器一致地访问页面：真实 User-Agent（Get-WinstBrowserHeaders）、禁用 UA-CH 客户端提示
        （不禁用的话无头模式会自报 HeadlessChrome，同样被站点拒绝）、限时等待后输出 DOM。
        浏览器用户数据目录指向**进程级复用的临时 profile**（Get-WinstBrowserProfileDir，不碰用户正在
        使用的浏览器配置）：每次新建 profile 会反复触发新用户目录的首次运行导入器扫描，又慢又吵；
        抓取失败时删掉该 profile 重建（防坏目录复用）；正常退出不删，残留由下一个进程按 24 小时清理。
        代理按 Get-WinstProxyAttempts 的元数据口径（auto：系统默认连接 → 显式代理重试；always / download-direct：只用显式代理；off：系统默认连接）。
        未配置显式代理时均采用系统默认连接，仍可能使用系统代理 / PAC。
        抓取结果经管道直读（Invoke-WinstCapturedCommand，子进程不接触当前控制台），**不落临时文件**：
        `Start-Process -RedirectStandardOutput` 写文件再读的写法有句柄竞态——Edge 主进程退出 ≠ 输出流关闭
        （子进程或重定向复制仍在写），紧接着读文件会撞上「文件正由另一进程使用」。
        部分站点（如 filezilla-project.org）会拒绝 IWR / curl / 下载引擎（403），本函数抓取正常；页面里带签名的
        安装包地址（?h=…&x=…）下载引擎能正常下载——所以只有「抓页面」这一步需要浏览器。

        **两条通道**：`--dump-dom`（走子进程 stdout，快）与 DevTools 协议（走 WebSocket，见
        Get-WinstBrowserPageHtmlByDevTools）。**提权进程里只用后者**：Edge 从提权进程启动时会把自己降权重启，
        重定向到 winst 的 stdout / stderr 一个字都收不到（profile 却建得好好的、也没有崩溃），
        `--dump-dom` 因此在提权进程里注定空白；winst 安装和刷新都跑在提权进程里，这条不是偶发。
        非提权进程先走 `--dump-dom`，拿不到内容再用 CDP 兜一次。

        非提权进程两条通道都失败才会报错；提权进程只用 CDP，失败即报错（`--dump-dom` 在那里必然空白，
        不再空跑一轮）。`--dump-dom` 这条还会先清掉占着 profile 的残留浏览器
        （Stop-WinstBrowserProfileProcesses）：profile 被占用时它会把命令行转交给在跑的实例、自己立刻退出，
        stdout 同样为空；清理后仍拿不到内容时删掉 profile、换新目录再试一轮（每个代理最多两轮）。
    .OUTPUTS
        @{ Ok; Html; Error; Engine }
    #>
    param(
        [hashtable]$Context,
        [Parameter(Mandatory = $true)][string]$Url,
        [Collections.ArrayList]$Sessions
    )

    $result = @{ Ok = $false; Html = ''; Error = ''; Engine = '' }
    $deadline = [datetime]::UtcNow.AddSeconds(60)
    if ($null -ne $Sessions) {
        return Get-WinstBrowserPageHtmlByDevTools -Context $Context -Url $Url -Deadline $deadline -Sessions $Sessions
    }
    # 提权与否决定先走哪条通道（见上方说明）：提权进程里 --dump-dom 的 stdout 是空的，先试它只会白等一轮
    try {
        $isElevated = (New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole(
            [Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { $isElevated = $false }

    if ($isElevated) {
        $viaDevTools = Get-WinstBrowserPageHtmlByDevTools -Context $Context -Url $Url -Deadline $deadline
        $result.Engine = [string]$viaDevTools.Engine
        if ($viaDevTools.Ok) {
            $result.Html = [string]$viaDevTools.Html
            $result.Ok = $true
            return $result
        }
        # 提权进程里 --dump-dom 必然拿不到输出（浏览器会降权重启、重定向的管道不跟着走）：
        # 再走一轮只会白等 2 轮 × 超时，这里直接给结论
        $result.Error = ('DevTools 抓取失败：{0}。提权进程里不能再用 --dump-dom（浏览器会降权重启、stdout 收不到内容）；请确认系统 Edge 可用，或检查 proxy / proxyMode 设置。' -f [string]$viaDevTools.Error)
        return $result
    }

    $exe = Get-WinstSystemBrowserExe
    if (-not $exe) {
        $result.Error = '系统里没有找到 Microsoft Edge（Windows 自带的浏览器内核，无头抓取只用它）'
        return $result
    }
    $result.Engine = Split-Path -Leaf $exe

    $ua = (Get-WinstBrowserHeaders)['User-Agent']

    $attempts = @(Get-WinstProxyAttempts -Context $Context)
    $lastError = ''
    foreach ($proxyUrl in $attempts) {
        # 同一代理最多两轮：第一轮用复用的 profile，失败后删掉它、第二轮自动换新目录
        for ($round = 1; $round -le 2; $round++) {
            if ([datetime]::UtcNow -ge $deadline) { $lastError = '浏览器操作已达到整体超时限制'; break }
            try {
                $profileDir = Get-WinstBrowserProfileDir
                # 上一次抓取（或上一次刷新）残留的实例会占着这个 profile，先清掉（见上方说明）
                Stop-WinstBrowserProfileProcesses -ProfileDir $profileDir -Deadline $deadline

                # 逐项按 Windows argv 规则加引号（Format-WinstCommandArgument）：profile 目录来自
                # %TEMP%，用户名带空格时（C:\Users\John Smith\...）不加引号会被空格截断，
                # 浏览器会把后半段当成要打开的地址，profile 落到非预期位置
                $argList = @(
                    '--headless=new'
                    '--disable-gpu'
                    '--no-first-run'
                    '--no-default-browser-check'
                    '--disable-extensions'
                    '--disable-features=UserAgentClientHint'
                    '--disable-blink-features=AutomationControlled'
                    ('--user-agent=' + (Format-WinstCommandArgument -Value $ua))
                    ('--user-data-dir=' + (Format-WinstCommandArgument -Value $profileDir))
                    '--virtual-time-budget=8000'
                )
                if ($proxyUrl) { $argList += ('--proxy-server=' + (Format-WinstCommandArgument -Value ([string]$proxyUrl))) }
                $argList += '--dump-dom'
                $argList += (Format-WinstCommandArgument -Value $Url)

                if ((Get-WinstState -Name WinstOptions) -and (Get-WinstState -Name WinstOptions).Verbose) {
                    $note = ''
                    if ($proxyUrl) { $note = ('（代理 {0}）' -f $proxyUrl) }
                    Write-Host ('  [verbose] 用系统浏览器抓取 {0}{1}' -f $Url, $note) -ForegroundColor DarkGray
                }

                $run = Invoke-WinstCapturedCommand -FilePath $exe -Arguments ($argList -join ' ') -TimeoutMs (Get-WinstBrowserRemainingMs -Deadline $deadline -LimitMs ([int]::MaxValue))
                if ($run.TimedOut) {
                    # 超时已经等了一整轮，换 profile 重试多半只是再等一轮：直接换下一个代理
                    $lastError = '浏览器抓取超时（60 秒未完成）'
                    Reset-WinstBrowserProfile -Deadline $deadline
                    break
                }
                if (-not $run.Ok) {
                    $lastError = ('启动系统浏览器失败：{0}' -f [string]$run.Error)
                    Reset-WinstBrowserProfile -Deadline $deadline
                    continue
                }

                $html = [string]$run.Text
                if ($null -eq $run.ExitCode -or $run.ExitCode -ne 0 -or -not $html) {
                    # 浏览器什么都没输出：把它的 stderr 尾部带上（顶多两百字符），否则只剩一句没有线索的提示
                    $lastError = '浏览器没有返回页面内容'
                    if ($null -eq $run.ExitCode) { $lastError = '读不到浏览器退出码，未确认抓取成功' }
                    elseif ($run.ExitCode -ne 0) { $lastError = ('浏览器抓取失败（退出码 {0}）' -f $run.ExitCode) }
                    $errText = ([string]$run.ErrText).Trim()
                    if ($errText) {
                        $errText = ($errText -replace '\s+', ' ')
                        if ($errText.Length -gt 200) { $errText = $errText.Substring($errText.Length - 200) }
                        $lastError += ('（浏览器输出：{0}）' -f $errText)
                    }
                    Reset-WinstBrowserProfile -Deadline $deadline
                    continue
                }

                # 站点返回人机校验页：这不是「页面结构变了」，清单也没有错。等它自动放行，耗尽后如实报被拦。
                if (Test-WinstBotChallengePage -Html $html) {
                    if ($round -eq 1) {
                        # 第一轮就撞上挑战页：多半是 profile 里的凭据失效，换一个干净 profile 再试一轮。
                        $lastError = '下载页要求人机验证'
                        Reset-WinstBrowserProfile -Deadline $deadline
                        continue
                    }
                    $result.Error = ('下载页 {0} 要求人机验证，自动抓取没有通过；清单地址本身未确认有误。' -f $Url)
                    return $result
                }

                $result.Html = $html
                $result.Ok = $true
                return $result
            } catch {
                $lastError = $_.Exception.Message
                Reset-WinstBrowserProfile -Deadline $deadline
            }
        }
    }

    if (@($attempts).Count -gt 1) { $lastError = ('{0}（直连与代理均失败）' -f $lastError) }

    # 非提权进程先试过 --dump-dom 了，再给 CDP 一次机会（有的环境里 stdout 管道就是收不到东西）
    $viaDevTools = Get-WinstBrowserPageHtmlByDevTools -Context $Context -Url $Url -Deadline $deadline
    if ($viaDevTools.Ok) {
        $result.Html = [string]$viaDevTools.Html
        $result.Ok = $true
        $result.Engine = [string]$viaDevTools.Engine
        return $result
    }
    $result.Error = ('{0}；改用 DevTools 协议抓取也失败：{1}' -f $lastError, [string]$viaDevTools.Error)
    return $result
}
