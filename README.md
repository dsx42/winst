# winst

Windows 软件包管理器（Windows PowerShell 5.1）：下载、安装、更新、卸载、批量部署，绿色免安装。

覆盖三种场景：联网安装、离线重装（U 盘套装）、局域网共享安装包（NAS 统一缓存）。

## 特性

- 用**一条命令**下载最新发布包并安装 winst，也可以解压后直接运行。
- 从**内置源、自定义 GitHub 源和本地清单**读取软件定义。支持固定直链、GitHub Releases、版本列表页、详情页、JSON、YAML、XML 接口和磁力链接。
- 按清单解压绿色版、运行安装程序、复制单文件，或**只下载软件包**。
- 按版本、摘要和清单规则**复用缓存**。`--offline` 使用已有的解析结果和本地安装包。
- **识别已有安装**并登记外部软件。更新和卸载前请核对[实际操作计划](docs/cli.md#uninstall)。
- `state.json` 损坏或丢失时，可用 `winst repair` 扫描本机并**重建安装台账**。

## 环境要求

- Windows 10 / 11，x64
- Windows PowerShell 5.1（系统自带，不依赖 pwsh 或任何外部 PowerShell 模块）
- 下载优先使用本机 FluxDown 桌面服务，服务未接单时可用 `FluxDown-CLI`。`FluxDown-CLI` 和解压引擎 `7-Zip-CLI` 均由 winst 按需安装。
- 需要无头浏览器渲染页面或自动点击取址的来源会使用 Microsoft Edge。标有「下载时需粘贴直链」的条目请按[终端提示](docs/cli.md#在终端粘贴下载直链)操作。

## 安装

### 一行命令（推荐）

```powershell
irm https://raw.githubusercontent.com/dsx42/winst/main/install.ps1 | iex
```

默认安装到 `%USERPROFILE%\winst\winst\`，首次安装时补齐桌面和开始菜单快捷方式。可以先查看引导脚本。

```powershell
irm https://raw.githubusercontent.com/dsx42/winst/main/install.ps1 | more
```

### 手动安装

从 [Releases](https://github.com/dsx42/winst/releases) 下载 `winst.zip`，解压后双击 `winst.cmd` 打开菜单。用这个副本安装或下载其他软件时，winst 也会检查安装根目录中的自身副本，缺失时尝试安装，联网时可自动更新。

下文用 `winst` 代指 `winst.cmd`。一行安装和手动解压都不会自动把它加入 PATH。请在 `winst.cmd` 所在目录打开命令提示符运行示例。如果使用 PowerShell，请把命令开头的 `winst` 换成 `.\winst.cmd`，例如 `.\winst.cmd help`。除帮助和版本查询外，默认会请求管理员权限。

### 从本地安装包安装（离线）

```bat
winst install winst --from D:\downloads\winst.zip
winst install winst --from D:\downloads\winst
```

`--from` 接受 release 压缩包或解压后的目录，不查软件源、不解析依赖、不联网。可加 `--install-root` 指定安装根目录；一行安装脚本也使用这种方式。

### 升级与卸载

- 重跑一行安装命令或使用 `install winst --from` 时，启动器存在且版本相同就跳过。需要重装或降级时，在 `--from` 命令中加 `--force`。这两种方式和自动更新都会保留安装目录中的 `lists\` 和根目录下的 `*.list`。
- 已登记的副本也可以用 `winst update winst` 更新。该命令按软件源中的安装规则处理，清理模式下只保留 `keep` 指定的内容。请把自定义清单放在[数据目录](#数据位置)中，或在更新前备份。
- `winst uninstall winst` 删除安装目录并回收已登记的系统项。默认数据目录保留，放在安装目录内的清单会随目录删除。建议在安装目录外用启动器的完整路径执行卸载，避免当前工作目录被占用。

## 快速上手

```bat
rem 无参数进入交互式菜单
winst
rem 搜索软件；查看详情（各源版本、安装状态、缓存状态）
winst search jdk
winst info jdk21
rem 只下载安装包
winst download vscode
rem 安装多个软件，软件源中有更高版本时按更新处理
winst install Rufus python3
rem 已安装软件（等价 list --installed）；已下载的安装包
winst list
winst list --cached
rem 检查更新（有可更新项时退出码 4），或更新全部软件
winst update --check
winst update --all
rem 卸载（id 区分大小写）、清理缓存中的旧包、扫描本机并校对安装台账
winst uninstall Rufus
winst clean
winst repair
rem 编辑并保存安装清单，再按清单批量安装
winst bundle edit setup.list
winst bundle install setup.list
rem 查看配置项；全部命令
winst config list
winst help
```

`--offline`、`--dry-run` 等[全局参数](docs/cli.md#全局参数)可以写在命令前后，例如 `winst --offline list` 和 `winst list --offline` 等效。

多项安装、更新或下载会在传输前[集中收集缺少的直链](docs/cli.md#在终端粘贴下载直链)。`--yes` 跳过常规确认，仍允许粘贴。无人值守可用 `winst update --all --yes --no-prompt`，缺少直链的项目会报错，其他独立项目继续处理。

### 制作 U 盘离线套装

在联网电脑上用 `winst bundle edit setup.list` 选好软件并保存。制作完整套件时请准备好所需直链，缺少必需文件会停止制作。

首次打包请使用空目录。重复打包会替换 `Modules\`、启动脚本、`LICENSE` 和同名安装清单等文件。

```bat
winst bundle pack setup.list E:\winst-kit
```

在目标电脑上从套装目录运行以下命令。若设置过 `WINST_PKG_DIR`，请加 `--pkg-dir` 指定 U 盘上 `apps` 的绝对路径。

```bat
.\winst.cmd bundle install setup.list --offline
```

## 配置

用 `winst config list` 查看当前配置和取值来源。一般配置项通过 `winst config set <key> <value>` 写入[数据目录](#数据位置)的 `config.json`。设置 FluxDown Token 时运行 `winst config set fluxdownToken`，按提示隐藏输入。

使用 `winst config reset proxy` 或在设置菜单输入 `-` 清除显式代理。当次指定的 `--proxy` 优先，即使配置为 `off` 也按 `always` 处理。代理模式、系统代理与 PAC、目录覆盖顺序见[配置表](docs/data-files.md#configjson)。

## 数据位置

- 数据目录默认为 `%USERPROFILE%\.winst\`，可用 `WINST_HOME` 覆盖。常用文件有 `config.json`、`lists\setup.list` 和默认包目录下的 `apps\winst.json`。软件源列表和清单缓存位于 `<pkgDir>\manifests\`，随包目录切换。
- 安装根目录默认为 `%USERPROFILE%\winst\`，包含安装台账 `state.json` 和各软件的安装目录。可用 `WINST_INSTALL_ROOT` 覆盖，命令行参数优先。
- 脚本同目录已有 `apps\` 时，优先于配置文件中的 `pkgDir`。命令行参数和 `WINST_PKG_DIR` 仍可覆盖它。
- 脚本同目录已有 `lists\` 时，`bundle` 优先在该目录读写安装清单，否则使用数据目录下的 `lists\`。
- 本地软件源清单还可放在脚本同目录的 `manifest.json` 或 `manifests\*.json`，无需添加软件源。

完整目录布局和数据格式见[数据文件](docs/data-files.md)，其他主题见[文档索引](docs/README.md)。

## 开发与发布

在仓库根目录运行 `build.cmd`，生成 `dist\winst\`、`dist\winst.zip` 和 `dist\winst.zip.sha512`。修改产品版本只需编辑根目录的 [VERSION.txt](VERSION.txt)。构建时版本号会写入发布模块。详见[开发与发布](docs/development.md)。
