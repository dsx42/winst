#Requires -Version 5.1

function Read-WinstSelfSourceText {
    # 本地来源只读文本，既不运行其中的脚本，也不为探测版本解压到磁盘。
    param([string]$Path, $Archive, [string]$RelativePath)

    if (-not $Archive) {
        $file = Join-WinstPath $Path $RelativePath
        if (Test-Path -LiteralPath $file -PathType Leaf) { return [IO.File]::ReadAllText($file) }
        return
    }

    $wanted = $RelativePath.Replace('\', '/')
    foreach ($entry in $Archive.Entries) {
        if ($entry.FullName.Replace('\', '/') -ine $wanted) { continue }
        $stream = $entry.Open()
        try {
            $reader = New-Object IO.StreamReader($stream)
            try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
        } finally {
            $stream.Dispose()
        }
    }
}

function Get-WinstSelfSourceVersion {
    <#
    .SYNOPSIS
        从本地目录或压缩包读取产品版本，供 winst install winst --from 比较来源与目标。
    .OUTPUTS
        @{ Ok; Version; Error }
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory = $true)][string]$Path)

    $result = @{ Ok = $false; Version = ''; Error = '' }
    $archive = $null
    try {
        if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
            if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
                $result.Error = ('找不到 winst 安装包：{0}' -f $Path)
                return $result
            }
            Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
            $archive = [IO.Compression.ZipFile]::OpenRead($Path)
        }

        # 发布包和旧开发树的函数直接返回常量。仅开发树的取版函数未内嵌版本时才读取 VERSION.txt。
        $constants = Read-WinstSelfSourceText -Path $Path -Archive $archive -RelativePath 'Modules\Winst.Core\Public\WinstConstants.ps1'
        if ($constants) {
            $version = ConvertFrom-WinstProductVersionText -Text $constants
            if (-not $version) {
                $text = Read-WinstSelfSourceText -Path $Path -Archive $archive -RelativePath 'VERSION.txt'
                if ($null -eq $text) { throw '开发树缺少 VERSION.txt' }
                $version = ConvertFrom-WinstVersionFileText -Text $text
            }
        } else {
            $module = Read-WinstSelfSourceText -Path $Path -Archive $archive -RelativePath 'Modules\Winst\Winst.psm1'
            $version = ConvertFrom-WinstProductVersionText -Text $module
        }

        if (-not $version) {
            $result.Error = ('找不到可读的 winst 产品版本：{0}' -f $Path)
            return $result
        }
        $result.Ok = $true
        $result.Version = $version
        return $result
    } catch {
        $result.Error = ('读取 winst 安装包版本失败：{0}' -f $_.Exception.Message)
        return $result
    } finally {
        if ($archive) { $archive.Dispose() }
    }
}
