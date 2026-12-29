# 开发与发布

## 运行与隔离

使用 Windows PowerShell 5.1，无需安装模块或配置 `PSModulePath`。目录布局见[两种模块形态](architecture.md#两种模块形态)，仓库约定见 [AGENTS.md](../AGENTS.md)。

在仓库根目录新开一个 Windows PowerShell 窗口。以下设置只影响当前会话及其子进程，验证结束后关闭该窗口。

```powershell
$lab = Join-Path $env:TEMP ('winst-dev-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $lab
$env:TEMP = $env:TMP = $lab
$env:WINST_HOME = Join-Path $lab 'home'
$env:WINST_INSTALL_ROOT = Join-Path $lab 'root'
$env:WINST_PKG_DIR = Join-Path $lab 'pkg'
$env:WINST_NO_ELEVATE = '1'
powershell -NoProfile -ExecutionPolicy Bypass -File .\winst.ps1 -v
powershell -NoProfile -ExecutionPolicy Bypass -File .\winst.ps1 config list --offline
```

并行验证时在每个窗口分别执行上述命令。共用数据目录或 Temp 会触发[实例锁](cli.md#单进程限制)。`WINST_HOME` 不会覆盖脚本旁已有的 `lists\`，测试清单编辑时还应隔离脚本目录。安装、更新、卸载和修复可能改动系统项，涉及注册表、环境变量、快捷方式或外部安装器的实验请用桩或隔离系统。`--offline` 限制 winst 的联网取源与下载，预览时的读写范围见 [CLI](cli.md#预览边界)。

根目录 `manifest.json` 是不跟踪的本地测试副本；正式软件源由独立的 `dsx42/winst-manifest` 仓库维护。仓库中有该文件时，构建检查 UTF-8 编码和 JSON 语法，并将其复制到 `dist/winst`，发布 zip 中不包含该文件。字段与来源规则须另用清单解析器验证。不要把本地测试改动作为正式源发布。

## 调试与模块扩展

- 用 `--verbose` 输出诊断信息。单独导入模块时用清单绝对路径并加 `-DisableNameChecking`，调用环境按 `.psd1` 注释导入依赖。
- 新模块须包含同名 `.psd1`、`.psm1` 和非空的 `Public\`。模块脚本点源 `Modules/Import-WinstFunctionFiles.ps1`，跨模块函数放 `Public\`。函数文件只定义函数，加载期声明类型的 `WinstState.Type.ps1` 除外。详见[模块结构与加载](architecture.md#模块结构与加载)。
- 新状态项在 `Initialize-WinstState` 声明。台账和索引按条目提交，写入后更新相关缓存，详见[数据文件](data-files.md#条目级写入与读缓存)。
- 新清单字段或枚举必须同步 [清单规范](manifest.md)，示例要能通过真实读取和解析函数。

### 环境变量

| 变量 | 作用 |
|---|---|
| `WINST_HOME` | 数据目录，存放配置、实例锁和默认的 `lists\`、`apps\` |
| `WINST_INSTALL_ROOT` | 软件安装根目录及 `state.json` 所在位置 |
| `WINST_PKG_DIR` | 包缓存、软件源列表和解析数据位置，优先于脚本旁的 `apps\` |
| `FLUXDOWN_URL`、`FLUXDOWN_TOKEN` | 分别覆盖 FluxDown 本机服务地址和 Token，取值顺序见[配置说明](data-files.md#configjson) |
| `WINST_DEV` | 设为 `1` 时强制重新导入模块 |
| `WINST_NO_ELEVATE` | 设为 `1` 时入口跳过自动提权。一行安装脚本启动子进程前会移除该变量 |
| `WINST_NO_LOCK` | 设为 `1` 时跳过数据目录锁和 Temp 锁，仅用于排障。并发写入仍可能覆盖数据 |
| `CI` | 设为 `1` 时构建成功后跳过等待，单次构建也可用 `build.cmd -NoPause` |

## 文件格式

| 文件 | 编码与换行 |
|---|---|
| `.ps1`、`.psm1`、`.psd1` | UTF-8 BOM + CRLF |
| `install.ps1` | UTF-8 无 BOM + CRLF，不写 `#Requires` |
| 仓库中的 `build.cmd`、`winst.cmd` | GBK + CRLF |
| Markdown | UTF-8 无 BOM，保留原文件的换行格式 |
| 本地测试清单 `manifest.json` | UTF-8，读取时兼容 BOM |
| winst 写出的 JSON 和 `.list` | UTF-8 无 BOM，使用 `Write-FileAtomic` |

`build.ps1` 检查 `Modules\` 下的脚本、`winst.ps1` 和构建脚本自身的 UTF-8 编码、BOM 和换行。存在 `install.ps1` 时按上表单独检查。构建不会修复源文件格式，也不检查批处理文件的编码。写入 PowerShell 源文件时，先将换行统一为 CRLF，再用 `[IO.File]::WriteAllText` 和 `New-Object System.Text.UTF8Encoding($true)` 显式写入 BOM。引导脚本使用 `$false`。 通过 `irm | iex` 执行时，前导 U+FEFF 会被 `iex` 当作命令名的一部分，导致执行失败。

## 验证

验证前先核对受影响的直接调用、动态分派和构建引用，清理失效的实现、参数与分支。在 Windows PowerShell 5.1 中执行模块语法检查，再运行上面的隔离入口。

```powershell
Get-ChildItem Modules -Recurse -File |
    Where-Object Extension -in '.ps1','.psm1','.psd1' |
    ForEach-Object {
        $e=$null
        [void][Management.Automation.Language.Parser]::ParseFile($_.FullName,[ref]$null,[ref]$e)
        if($e){ "$($_.FullName): $($e[0].Message)" }
    }
```

新的真实软件源需要扩展 YAML 语法时，以最小样本核对 [YAML 1.2.2](https://yaml.org/spec/1.2.2/)，在同一改动中同步更新解析器、验证样本与 [清单规范](manifest.md)（覆盖版本、顶层与文件项同名摘要层级、单项与多项序列、重复键及超出范围写法）。

核对清单字段与 [清单规范](manifest.md) 一致性时，可先用下列命令列出字段候选，再对照解析器读取点排除 UI 键及 `appliedEnv`、`remoteFresh`、`fileMeta`、`manifestOrigin` 等内部字段：

```powershell
Get-ChildItem Modules -Recurse -Filter *.ps1 | Select-String -AllMatches -Pattern "-Key\s+'([^']+)'" |
    ForEach-Object { foreach ($match in $_.Matches) { $match.Groups[1].Value } } | Sort-Object -Unique
```

针对实际改动验证成功、失败、取消和退出码。持久化字段要验证保存后重启读取，缓存要覆盖冷缓存、热缓存及写入失败。路径安全测试使用自建临时目录和链接。

跨模块调用要在开发树和合并后的发布树中分别验证。合并后所有函数共享模块作用域，可能掩盖开发树的导出问题。

界面列宽以 Windows Terminal 中的常见中日韩全角字形及合成 emoji 为估算目标：代理对作为一个码点，组合符不另占列，常见 ZWJ 序列、肤色、旗帜和带变体选择符的 emoji 按一个两列字形估算。终端版本、字体和未合成序列可能显示不同宽度；传统控制台与其它终端的 emoji 对齐不作保证，实际渲染需在目标终端人工检查。

## 构建

```powershell
$env:CI='1'
cmd /c build.cmd
```

交互构建可双击 `build.cmd`。它切换目录、转交参数并返回 `build.ps1` 的退出码。

`build.ps1` 读取根目录的 [VERSION.txt](../VERSION.txt)，再自动发现模块，检查目录、加载器、编码、函数重名及合并语法。构建时将版本写入发布模块的 `Get-WinstProductVersion` 和模块清单的 `ModuleVersion`，保留源码原样。发布包不需要 `VERSION.txt`。

构建脚本在暂存树运行 `winst.ps1 -v` 核对版本，再导入发布模块，从块式 YAML 单项序列读取版本号。最后检查压缩包条目和顶层布局。

- `dist/winst/` 是可直接运行的发布树。
- `dist/winst.zip` 包含 `winst.ps1`、`winst.cmd`、`LICENSE` 和合并后的 `Modules/Winst/`。
- `dist/winst.zip.sha512` 保存 `sha512sums` 格式的校验值。

构建开始会清空 dist；失败时不能将其中未完成的内容作为发布包。构建冒烟验证装配，不代替安装/卸载或具体缺陷回归。

## 发布

1. 编辑根目录的 [VERSION.txt](../VERSION.txt)，只写一行以点分隔的三段数字，不加 `v` 前缀。开发树首次取版后会缓存结果，修改后重新运行 `winst.cmd -v` 即可核对。
2. 完成验证和构建，tag 使用 `v<产品版本>`。
3. 上传同次生成的 winst.zip 与 winst.zip.sha512，资产名不带版本。

正式清单的 `_manifestVersion` 独立于产品版本，仅在软件源仓库修改清单时维护。

`irm | iex` 执行的 `install.ps1` 独立下载最新发布包 `winst.zip`。它在交互终端显示已写入的字节数，已知总长度时显示百分比并估算剩余时间，检查文件非空，并在服务器提供长度时核对收到的字节数。此步骤不下载或校验 `winst.zip.sha512`。

引导脚本用 `Expand-Archive` 解压并检查 `winst.ps1`，再通过 `powershell.exe -File` 执行 `install winst --from <解压目录>`。主入口处理提权，`Install-WinstSelf` 负责安装。引导脚本等待子进程结束并检查退出码，失败时抛出异常，最后尝试清理临时目录并恢复调用者的错误和进度偏好。脚本不使用 `param()`、`exit`、`$PSScriptRoot` 或本地模块依赖。
