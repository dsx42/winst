#Requires -Version 5.1

function Read-WinstAnswerText {
    <#
    .SYNOPSIS
        读一行交互输入并归一化；重定向、EOF 或读取异常返回 $null。
    .OUTPUTS
        [string] 空串表示交互回车；$null 表示未取得输入。
    #>
    param([string]$Prompt, [switch]$Raw)

    if (Test-WinstInputRedirected) { return $null }
    try {
        if ($Raw) {
            # 控制台明文整行读取，保留输入供调用方检查，空行与 EOF 分开处理。
            Write-Host $Prompt
            # Windows PowerShell 5.1 默认控制台输入缓冲区会截短带长查询串的地址。
            $reader = [IO.StreamReader]::new([Console]::OpenStandardInput(), [Console]::InputEncoding, $false, 65536)
            try { return $reader.ReadLine() } finally { $reader.Dispose() }
        }
        $answer = Read-Host $Prompt
    } catch [Management.Automation.PipelineStoppedException] { throw }
    catch { return $null }
    if ($null -eq $answer) { return $null }
    return ([string]$answer).Trim()
}
