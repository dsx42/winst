#Requires -Version 5.1

function Get-WinstBrowserClickedLink {
    <#
    .SYNOPSIS
        用系统自带的 Microsoft Edge（无头 + DevTools 协议）点开页面上的下载按钮，取回浏览器真正发起的下载地址。
    .DESCRIPTION
        给「下载地址不写在页面里、点了按钮才生成」的站点用（如 Google Chrome 的下载页：地址在点击时由页面脚本
        拼出来、直接触发下载）。流程：打开 pageUrl → 依次执行 click 的每一步（定位元素 + 派发真实鼠标点击）→
        监听浏览器上报的下载事件取得地址。取得地址后结束取址点击，下载交给 FluxDown。
        每步可以带一点容错：这一步没找到可点的元素就跳过并在 --verbose / 备注里说明——真正判定成败的是
        「最后有没有拿到下载地址」，拿不到就报明原因，并列出点击期间观察到的「像安装包」的请求地址便于排查。
        若调用方传入 HashClickSpecs（软件源 source.hashClick），取址成功后再按该序列点控件，
        从可见文案读唯一十六进制摘要（见 Get-WinstBrowserPageHash）。
    .OUTPUTS
        @{ Ok; DownloadUrls; Html; PageHash; Error; Notes }
    #>
    param(
        [hashtable]$Context,
        [Parameter(Mandatory = $true)][string]$Url,
        [Parameter(Mandatory = $true)]$ClickSpecs,
        [switch]$WantHtml,
        $HashClickSpecs,
        [Collections.ArrayList]$Sessions
    )

    $result = @{ Ok = $false; DownloadUrls = @(); Html = ''; PageHash = ''; Error = ''; Notes = @() }
    $attempts = @(Get-WinstProxyAttempts -Context $Context)
    $lastError = ''
    $overallDeadline = [DateTime]::UtcNow.AddSeconds(90)

    foreach ($proxyUrl in $attempts) {
        if ([DateTime]::UtcNow -ge $overallDeadline) { $lastError = '浏览器操作已达到整体超时限制'; break }
        $session = $null
        try {
            if ((Get-WinstState -Name WinstOptions) -and (Get-WinstState -Name WinstOptions).Verbose) {
                $note = ''
                if ($proxyUrl) { $note = ('（代理 {0}）' -f $proxyUrl) }
                Write-Host ('  [verbose] 用系统浏览器点击下载按钮取地址 {0}{1}' -f $Url, $note) -ForegroundColor DarkGray
            }

            $session = New-WinstDevToolsSession -ProxyUrl $proxyUrl -TimeoutSec 90 -Deadline $overallDeadline
            if (-not $session.Ok) { $lastError = [string]$session.Error; continue }

            Start-WinstDevToolsNavigation -Session $session -Url $Url

            # 等页面加载完（Page.loadEventFired）+ 一小段脚本挂载时间：按钮的点击处理器是随后才挂上的，
            # 不等就点会点空。超时也继续往下走（有的页面长轮询，永远不给 loadEventFired）。
            $readyDeadline = $overallDeadline
            $readyCap = [DateTime]::UtcNow.AddSeconds(25)
            if ($readyCap -lt $readyDeadline) { $readyDeadline = $readyCap }
            while (-not $session.LoadEventFired -and [DateTime]::UtcNow -lt $readyDeadline) {
                Wait-WinstDevToolsMessages -Session $session -Milliseconds 100
            }
            if (-not $session.LoadEventFired) {
                $result.Notes += ('页面在 25 秒内没有报告加载完成，仍继续尝试点击 {0}' -f $Url)
            }
            $firstStep = $true

            # 人机校验页会随时间自动放行：在整体截止时间内轮询，耗尽后如实报「要求人机验证」，
            # 而不是把校验页当正常 DOM 继续点击，得出「页面结构变了」的误报。
            if (Wait-WinstBrowserChallengeCleared -Session $session -Url $Url -Deadline $overallDeadline) {
                $lastError = ('页面 {0} 要求人机验证，自动取址没有通过；清单地址本身未确认有误。' -f $Url)
                continue
            }

            foreach ($step in $ClickSpecs) {
                if ($session.Downloads.Count -gt 0) { break }
                $stepLabel = Format-LinkSpec -Spec $step
                $stepResult = $null
                if ($firstStep) {
                    $firstStep = $false
                    $stepResult = Invoke-WinstBrowserClickStep -Session $session -Spec $step -OnlyIfReady
                    if (-not $stepResult.Clicked) {
                        Wait-WinstDevToolsMessages -Session $session -Milliseconds 2500 -UntilDownload
                    }
                }
                for ($attempt = 1; $attempt -le 3 -and -not $session.Downloads.Count -and
                        (-not $stepResult -or -not $stepResult.Clicked); $attempt++) {
                    $stepResult = Invoke-WinstBrowserClickStep -Session $session -Spec $step
                    if ($stepResult.Clicked) { break }
                    # 目标可能还在渲染（点开条款弹层有动画）：等一下再找一次
                    if ($attempt -lt 3) { Wait-WinstDevToolsMessages -Session $session -Milliseconds 1500 -UntilDownload }
                }
                if ($session.Downloads.Count) { break }
                if ($stepResult.Clicked) {
                    if ((Get-WinstState -Name WinstOptions) -and (Get-WinstState -Name WinstOptions).Verbose) {
                        Write-Host ('  [verbose] 已点击「{0}」' -f $stepLabel) -ForegroundColor DarkGray
                    }
                    Wait-WinstDevToolsMessages -Session $session -Milliseconds 2500 -UntilDownload
                } else {
                    $reason = ''
                    if ($stepResult.Error) { $reason = ('：{0}' -f $stepResult.Error) }
                    # 「校验没通过」不是页面结构变了：措辞分开，避免让人去改一份本来正确的清单。
                    if ([string]$stepResult.Error -like '*人机校验*') {
                        $lastError = ('页面 {0} 内嵌的人机校验没有通过，下载按钮因此没有渲染；清单地址本身未确认有误。' -f $Url)
                        break
                    }
                    $result.Notes += ('点击步骤「{0}」没有点到（{1}）{2}' -f $stepLabel, '可能页面结构变了', $reason)
                }
            }

            # 等浏览器把下载地址交出来（受整体超时约束）
            $downloadDeadline = [DateTime]::UtcNow.AddSeconds(20)
            if ($overallDeadline -lt $downloadDeadline) { $downloadDeadline = $overallDeadline }
            while ($session.Downloads.Count -eq 0 -and [DateTime]::UtcNow -lt $downloadDeadline) {
                Wait-WinstDevToolsMessages -Session $session -Milliseconds 500 -UntilDownload
            }

            if ($session.Downloads.Count) { Wait-WinstDevToolsMessages -Session $session -Milliseconds 150 }
            # 版本与就近摘要使用取址后的快照，hashClick 可能切换页面或替换内容。
            if ($WantHtml) {
                $html = Get-WinstDevToolsValue -Session $session -Expression 'document.documentElement.outerHTML'
                if ($html) { $result.Html = [string]$html }
            }

            if ($session.Downloads.Count -eq 0) {
                $lastError = ('点击下载页 {0} 上的按钮后，浏览器没有发起任何下载（页面结构或交互流程可能变了）' -f $Url)
                # 没有下载事件时先区分「被拦」与「页面变了」：页面内嵌的校验控件没通过时，
                # 依赖它的下载按钮永不渲染，报「页面结构变了」会让人去改一份本来正确的清单。
                $pendingHtml = [string](Get-WinstDevToolsValue -Session $session -Expression 'document.documentElement.outerHTML')
                if (Test-WinstBotChallengePending -Html $pendingHtml) {
                    $lastError = ('页面 {0} 内嵌的人机校验没有通过，下载按钮因此没有出现；清单地址本身未确认有误。' -f $Url)
                    continue
                }
                $candidates = @(Get-DistinctValues -Values @($session.Requests))
                if ($candidates.Count -gt 0) {
                    $shown = @($candidates | Select-Object -First 5)
                    $lastError += ('；点击期间观察到的候选地址：{0}' -f ($shown -join '、'))
                }
                continue
            }

            # hashFrom: "page" 且声明了 source.hashClick：取址成功后再按清单点控件 / 读可见摘要
            if ($HashClickSpecs -and -not $result.PageHash) {
                $pageHash = Get-WinstBrowserPageHash -Session $session -HashClickSpecs $HashClickSpecs -Deadline $overallDeadline
                if ($pageHash) { $result.PageHash = [string]$pageHash }
            }

            $result.DownloadUrls = @(Get-DistinctValues -Values @($session.Downloads))
            $result.Notes += ('下载地址由系统浏览器（{0}）点击页面按钮取得。' -f [string]$session.Engine)
            $result.Session = $session
            $null = $Sessions.Add($session)
            $session = $null
            $result.Ok = $true
            $lastError = ''
            break
        } catch {
            $lastError = $_.Exception.Message
        } finally {
            Close-WinstDevToolsSession -Session $session
            if ($session -and $session.CleanupError) { $result.Ok = $false; $lastError += ('；' + $session.CleanupError) }
        }
    }

    if (-not $result.Ok) {
        $result.Error = $lastError
        if (@($attempts).Count -gt 1) { $result.Error = ('{0}（直连与代理均失败）' -f $lastError) }
    }
    return $result
}
