#Requires -Version 5.1

function Test-WinstTerminalInput {
    <#
    .SYNOPSIS
        判断当前 PowerShell 控制台能否读键盘，输出重定向不影响输入。
    #>
    if ($Host.Name -ne 'ConsoleHost' -or -not [Environment]::UserInteractive -or (Test-WinstInputRedirected)) { return $false }
    foreach ($token in [Environment]::GetCommandLineArgs()) {
        if ($token -match '^-(?:f(?:ile)?|c(?:ommand)?|enc(?:odedCommand)?)$') { break }
        if ($token -match '^-noni') { return $false }
    }
    # 宿主可能存在控制台但没有可读的输入句柄；只查询状态，不消费按键。
    try { $null = [Console]::KeyAvailable } catch { return $false }
    return $true
}
