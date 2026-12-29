#Requires -Version 5.1

function Resolve-WinstDetectFiles {
    <#
    .SYNOPSIS
        展开 detect.pathGlob，按完整路径排序并返回全部匹配文件。
    .DESCRIPTION
        用 Get-Item -Path 保留目录名中的通配符。命中文件即设置 Result.Found，
        版本能否识别及多个版本中应选哪一个由调用方判断。
    .OUTPUTS
        [IO.FileInfo] 匹配到的文件，未声明 pathGlob 或没有命中时无输出。
    #>
    param(
        [hashtable]$Context,
        $Detect,
        [string]$InstallDir,
        [hashtable]$Result
    )

    $glob = Expand-PlanPlaceholders -Value (Get-EntryString -Entry $Detect -Key 'pathGlob') `
        -InstallDir $InstallDir -InstallRoot $Context.InstallRoot
    if (-not $glob) { return }
    if ($glob -notmatch '^(?:[A-Za-z]:[\\/]|\\\\)') {
        if (-not $InstallDir) { throw '相对 detect.pathGlob 需要有效安装目录' }
        $resolved = Resolve-WinstSafeChildPattern -Root $InstallDir -Child $glob -Label 'detect.pathGlob'
        if (-not $resolved.Ok) { throw $resolved.Error }
        $glob = [string]$resolved.Path
    }

    try {
        $files = @(Get-Item -Path $glob -Force -ErrorAction SilentlyContinue |
            Where-Object { -not $_.PSIsContainer } | Sort-Object -Property FullName)
    } catch { return }
    if ($files.Count) { $Result.Found = $true }
    return $files
}
