#Requires -Version 5.1

function Read-WinstIndexSelection {
    <#
    .SYNOPSIS
        统一编号选择（单选 / 多选）：越界与非法输入都说清原因并重新提示，不静默当成取消。
    .DESCRIPTION
        编号按列表显示的顺序从 1 开始，支持 `1 3 5` / `1,3` / `1、3` 这类写法：
        - 回车或 `b` 返回上一层，`q` 退出。
        - -Actions 指定附加按键到 Action 的映射，其含义由调用方定义；
        - 越界：`没有这个编号（可选 1 - N），请重新输入。`；非数字：`「x」不是编号，…`；
        - 单选场景给出多个编号：`这里只能选一个编号，请重新输入。`。
    .OUTPUTS
        @{ Action; Indexes }   Indexes 为 0 基下标
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Prompt,
        [Parameter(Mandatory = $true)][int]$Count,
        [switch]$AllowMultiple,
        [hashtable]$Actions = @{}
    )

    $rangeText = '1 - {0}' -f $Count

    while ($true) {
        $text = Read-WinstAnswerText -Prompt $Prompt
        if (-not $text -or $text -ieq 'b') { return @{ Action = 'back'; Indexes = @() } }
        if ((Test-WinstQuitKey -Text $text)) { return @{ Action = 'quit'; Indexes = @() } }
        if ($Actions.ContainsKey($text)) { return @{ Action = $Actions[$text]; Indexes = @() } }
        if ($Count -eq 0) {
            Write-Host '  请选择上面列出的操作，或按回车返回。' -ForegroundColor Yellow
            continue
        }

        $resolved = Resolve-WinstSelectionText -Text $text -Count $Count
        $indexes = @()
        if ($resolved.Ok) {
            foreach ($n in @($resolved.Numbers)) { $indexes += ([int]$n - 1) }
        } elseif ($resolved.Bad) {
            Write-Host (Get-WinstSelectionErrorText -Resolved $resolved -Count $Count -Suffix '（b = 返回）') -ForegroundColor Yellow
            continue
        }
        if ($indexes.Count -eq 0) {
            Write-Host ('  请输入编号（可选 {0}）。' -f $rangeText) -ForegroundColor Yellow
            continue
        }
        if (-not $AllowMultiple -and $indexes.Count -gt 1) {
            Write-Host '  这里只能选一个编号，请重新输入。' -ForegroundColor Yellow
            continue
        }

        return @{ Action = 'select'; Indexes = @($indexes) }
    }
}
