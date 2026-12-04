# AGENTS.md

Windows 软件包管理器，目标运行时为 **Windows PowerShell 5.1**（`CompatiblePSEditions = Desktop`），不以 pwsh 7 为基准。运行入口为 `winst.cmd` → `winst.ps1` → `Modules\Winst.*`；模块函数仅供仓库内部使用。`build.cmd`（`build.ps1`）负责打包；`dist/` 与根目录测试用 `manifest.json` 均在 `.gitignore` 中（正式目录由独立仓库 `dsx42/winst-manifest` 分发）。

## 编码与实现红线

优先使用 Windows PowerShell 5.1 原生命令，仅在原生命令无法满足时使用 .NET API。

| 文件类型 | 要求 |
|---|---|
| `.ps1` / `.psm1` / `.psd1` | **UTF-8 with BOM + CRLF**（5.1 按 ANSI 读无 BOM 会静默乱码；`build.ps1` 校验但不自动修） |
| `install.ps1` | **UTF-8 无 BOM + CRLF**；不写 `#Requires`、`param()`、`$PSScriptRoot`、`exit` 或本地依赖（`irm \| iex` 执行） |
| `build.cmd`、`winst.cmd` | **GBK（cp936）+ CRLF**（不在 `build.ps1` 校验范围内） |
| winst 写出的数据文件 | **UTF-8 无 BOM**（统一经 `Write-FileAtomic`） |

写 `.ps1` 用 `[IO.File]::WriteAllText` + `New-Object System.Text.UTF8Encoding($true)` 显式控制 BOM 与 CRLF，不依赖 `Set-Content` 隐式编码。

## 模块机制与分层

- 自动发现 `Modules\` 下模块，`.psm1` 按路径排序点源 `Private\**` → `Public\**` 并用 AST 导出 `Public\`；新增函数无需改加载器 / 入口 / 构建脚本，跨模块调用一律放 `Public\`。
- 函数文件**只定义函数**，加载期不执行逻辑（唯一例外：`WinstState.Type.ps1` 的 `Add-Type`）。
- 依赖严格单向，**不用 `RequiredModules`**（避免查 `PSModulePath`），依赖写在各 `.psd1` 头部注释中并与实际调用保持一致。

```text
Core      零依赖：上下文、配置、路径安全、原子 IO、JSON/YAML、状态、字段读取、纯格式化（及删目录原语）
Version   Core                        | Net       Core
Ui        Core（仅显示/输入原语）      | System    Core、Version
Manifest  Core、Version               | Store     Core、Version、Net、System
Browser   Core、Net                   | Engine    Core、Net、Store、Version
Catalog   Core、Net、Browser、Version、Manifest、Store
Install   Core、Ui、Version、Manifest、Store、System、Net、Engine、Catalog
App       Core、Ui、Version、Manifest、Store、Install、Catalog
```

判据：函数需要调用更高层模块即放错层（优先由调用方传数据）；需查台账/软件源的页面放 `App` 或对应领域模块，绝不塞进 `Ui`。

## 关键运行时约定

- **状态与台账**：跨模块状态只走 `Get/Set/Test/Remove-WinstState`，新增项须在 `Initialize-WinstState` 声明，赋值必须写 `$null = Set-WinstState ...` 防泄漏输出流。写文件走 `Write-FileAtomic`，写台账/索引后调 `Reset-*`。台账与索引按条目重读后落盘（`Save-WinstInstalledAppEntry`、`Remove-WinstUninstallLedgerEntry`、`Save-WinstRepairState`、`Update-WinstPackageCacheIndex`），**禁止**回写流程开始时的旧 `$state`；读缓存副本的嵌套字典/数组按引用共享，改台账须整条替换（`Set-WinstInstalledApp`）。
- **CLI 与退出码**：`winst.ps1` 不用 `param()` / `CmdletBinding()`（从 `$args` 读），不支持点源（验证用 `-File`）；全局开关在命令前后均有效且同时支持 `--x <值>` / `--x=<值>`。退出码：`0` 成功/取消，`1` 参数/内部错误/锁冲突，`2` 网络，`3` 安装/卸载/校验失败，`4` `update --check` 有可更新项（**不是错误**）。
- **外部进程**：拼参前用 `Test-WinstArgumentSafe` 拦引号与控制字符，一律走 `Format-WinstCommandArgument`；必须显式校验 `ExitCode`（拿不到就报错，不猜测）；需隔离控制台走 `Invoke-WinstCapturedCommand`。
- **文档与清单**：注释与文档一律中文，**只描述当前代码**，不写变更记录或会漂移的具体数字。改动清单字段/枚举必须**同一改动同步** [docs/manifest.md](docs/manifest.md)（写全枚举/默认值/适用类型/互斥关系，示例须可被真实解析器通过）；新增软件源优先验证官方 API / 元数据。

## 验证流程

**每次改动后、验证前，必须主动清理废弃代码**：沿受影响的调用链核对直接调用、动态分派与构建引用，同次删除失效的实现、函数、参数和分支。

无测试框架与 CI，改完须在 Windows PowerShell 5.1 手动验证：

```powershell
# 1. 语法检查
Get-ChildItem Modules -Recurse -Filter *.ps1 |
    ForEach-Object { $e=$null; [void][Management.Automation.Language.Parser]::ParseFile($_.FullName,[ref]$null,[ref]$e); if($e){ "$($_.Name): $($e[0].Message)" } }

# 2. 入口检查（开发树；可配 WINST_DEV=1 强制重载）
powershell -NoProfile -ExecutionPolicy Bypass -File .\winst.ps1 -v
powershell -NoProfile -ExecutionPolicy Bypass -File .\winst.ps1 config list

# 3. 打包与暂存树冒烟（含编码与 YAML 冒烟）
$env:CI='1'; cmd /c build.cmd
```

隔离实验前设 `WINST_NO_ELEVATE=1`，将 `WINST_HOME` / `WINST_INSTALL_ROOT` / `WINST_PKG_DIR` 指到 `%TEMP%` 下独立目录（并行实验还须隔离 `TEMP` / `TMP`），加 `--offline` 避免联网。

## 按需查阅（代码与文档导航）

| 主题 | 文档 / 代码位置 |
|---|---|
| 架构、模块加载、YAML 解析实现 | [docs/architecture.md](docs/architecture.md) |
| 安装暂存 `.winst-stage`、`clean` / `keep`、卸载与修复 | [docs/install-flows.md](docs/install-flows.md) |
| 台账、缓存索引、锁与数据文件格式 | [docs/data-files.md](docs/data-files.md) |
| CLI 命令、开关与退出码 | [docs/cli.md](docs/cli.md) |
| 第三方软件源清单规范（唯一参考） | [docs/manifest.md](docs/manifest.md) |
| 隔离调试、编码校验、构建与发布流程 | [docs/development.md](docs/development.md) |
| 唯一版本号来源 / 构建 / 模块发现 | `Winst.Core\Public\WinstConstants.ps1`（`Get-WinstProductVersion`）/ `build.ps1` / `winst.ps1` |
| CLI 分发 / 来源解析 / 安装七阶段 / 版本检测 | `Winst.App` / `Winst.Catalog\Private\Resolve-*Source.ps1` / `Winst.Install`（`Invoke-WinstAppInstall`、`Get-WinstVersionFrom*.ps1`） |
| 路径安全 / 命令行转义 / 单进程锁 | `Winst.Core`（`Resolve-WinstSafeChildPath`、`Test-WinstProtectedDirectory`、`Format-WinstCommandArgument`、`Enter-WinstInstanceLock`） |

## 不要做

- **不过度设计或过度防御**：采用能满足当前需求的最简单实现；同一次操作中信任边界未变时复用已有校验；不为了筛查重解析点或核对内容而递归扫描交付目录、已有 `overwrite` 目标或 `keep` 命中子树。
- **不把软件定义写进脚本**：URL、版本、下载规则只放清单。
- **不忽略 id 大小写**：台账、缓存、清单合并一律用 `New-WinstOrdinalDictionary`。
- **不做静默兜底**：解析、校验、退出码或文件操作失败须明确报错，不猜地址或版本。
- **不直接 `Join-Path` 清单路径**：相对路径过 `Resolve-WinstSafeChildPath` / `Resolve-WinstSafeChildPattern`，删前过 `Test-WinstProtectedDirectory` 与重解析点检查。
- **不破坏分层**：绝不让 `Ui` 依赖业务模块。
