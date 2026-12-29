#Requires -Version 5.1
<#
    WinstConstants.ps1  (Winst.Core / Public)

    全模块共用的只读常量。

    为什么放在 Winst.Core
    ---------------------
    这些值被多个模块引用（例如内置源名被 Winst.Manifest、Winst.Catalog、
    Winst.Install、Winst.App 使用）。模块作用域变量在其它模块里看不到，
    因此以函数形式导出：

        Get-WinstProductVersion         产品版本
        Get-WinstOfficialManifestName   内置源名

    以函数形式提供，调用方拿到的值一律只读。
#>

function ConvertFrom-WinstVersionFileText {
    <#
    .SYNOPSIS
        校验 VERSION.txt 的三段数字，保留各段前导零。
    #>
    param([string]$Text)

    $version = $Text.Trim()
    $parsed = $null
    if ($version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$' -or -not [version]::TryParse($version, [ref]$parsed)) {
        throw 'VERSION.txt 应只写一行版本号，使用三段以点分隔的数字，不加 v 前缀。'
    }
    return $version
}

function Get-WinstProductVersion {
    <#
    .SYNOPSIS
        返回当前运行副本的产品版本。开发树首次读取后缓存，构建时将函数体替换为固定返回值。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $version = Get-WinstState -Name WinstProductVersion
    if (-not $version) {
        $path = Join-Path $PSScriptRoot '..\..\..\VERSION.txt'
        $version = ConvertFrom-WinstVersionFileText -Text (Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop)
        $null = Set-WinstState -Name WinstProductVersion -Value $version
    }
    return $version
}

function Get-WinstRuntimeFileNames {
    <#
    .SYNOPSIS
        复制当前运行树时需要的根目录文件。离线套件自行生成启动器，合并模块已内嵌版本。
    #>
    param([switch]$IncludeLauncher)

    'winst.ps1'
    if ($IncludeLauncher) { 'winst.cmd' }
    'LICENSE'
    if ($MyInvocation.MyCommand.ModuleName -eq 'Winst.Core') {
        # 先确认开发树能取得版本，避免交付后才在登记或首次启动时发现文件无效。
        $null = Get-WinstProductVersion
        'VERSION.txt'
    }
}

function Get-WinstOfficialManifestUrl {
    <#
    .SYNOPSIS
        内置清单的 raw 地址。

    .DESCRIPTION
        这是内置源的地址，用户不应修改或删除；
        Ensure-OfficialManifest 会把它改回原值。

        内置源仓库只存放清单文件，**没有 release**：软件包一律来自清单条目自己声明的
        `source.repo` / 地址，所以内置源不需要、也不会去读该仓库的 release。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return 'https://raw.githubusercontent.com/dsx42/winst-manifest/main/manifest.json'
}

function Get-WinstOfficialManifestName {
    <#
    .SYNOPSIS
        内置源名，即内置源仓库的「用户名/仓库」。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return 'dsx42/winst-manifest'
}

function Get-WinstLocalManifestName {
    <#
    .SYNOPSIS
        自动发现的本地清单所使用的固定源名。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return 'local'
}

function Get-WinstManifestSourcesFileName {
    <#
    .SYNOPSIS
        共享源列表的文件名，位于 <pkgDir>\manifests 下。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return 'sources.json'
}

function Get-WinstListFileName {
    <#
    .SYNOPSIS
        默认安装清单文件名。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return 'setup.list'
}

function Get-WinstListKindText {
    <#
    .SYNOPSIS
        安装清单的展示名称。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return '安装清单'
}

function Get-WinstMainFileDestNote {
    <#
    .SYNOPSIS
        清单给主包写了 dest 时追加的提示。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return '主包会按条目类型安装到软件目录，软件源里给主包填写的 dest（落位路径）已忽略；dest 只用于附加文件。'
}

function Get-WinstHttpCacheTtlSec {
    <#
    .SYNOPSIS
        进程内 HTTP 响应缓存的 TTL（秒）。
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param()

    return 600
}

function Get-WinstStateSchemaVersion {
    <#
    .SYNOPSIS
        当前安装台账的结构版本。
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param()

    return 2
}

function Get-WinstDownloadEngineId {
    <#
    .SYNOPSIS
        下载引擎的清单 id。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return 'FluxDown-CLI'
}

function Get-WinstDownloadEngineExe {
    <#
    .SYNOPSIS
        下载引擎的主程序。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return 'fluxdown.exe'
}

function Get-WinstExtractEngineId {
    <#
    .SYNOPSIS
        解压引擎的清单 id。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return '7-Zip-CLI'
}

function Get-WinstExtractEngineExe {
    <#
    .SYNOPSIS
        解压引擎的主程序。
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return '7z.exe'
}
