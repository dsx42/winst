# 命令行接口

```
winst [全局参数] <命令> [命令参数]
```

不带任何命令直接运行 `winst` 会进入交互式菜单。

## 全局参数

写在命令之前或之后都可以（`winst --pkg-dir D:\pkg list` 等价于 `winst list --pkg-dir D:\pkg`），也支持 `--pkg-dir=<路径>` 写法。`--pkg-dir`、`--install-root`、`--proxy` 必须带非空取值；行尾缺值、后接开关或使用等号空值均属于参数错误，以退出码 `1` 退出。

| 参数 | 说明 |
|---|---|
| `--pkg-dir <路径>` | 安装包位置（覆盖配置），允许本地路径或 UNC 网络共享 |
| `--install-root <路径>` | 软件安装位置（覆盖配置），只允许本地路径，不支持 UNC 或网络映射盘 |
| `--proxy <地址>` | 代理地址，如 `http://127.0.0.1:7890` |
| `--offline` | 严格离线：不联网，只用已有的解析结果与缓存。软件源（含本地清单）要先刷新过一次才有解析结果 |
| `--dry-run` | 预览命令，不下载包或安装 / 卸载；显式软件源预览仍可能联网，详见[预览边界](#预览边界) |
| `--yes` / `-y` | 非交互确认 |
| `--verbose` | 输出详细日志（HTTP、来源解析、文件匹配等） |

`install` / `download` 的 `--source`、`--from`、`--keep` 以及 `update` 的 `--source` 同样拒绝行尾缺值、后接开关和等号空值；`--keep` 至少指定一个保留路径。带值参数必须紧跟非空值，全局开关也不能插在参数与取值之间（如 `install sample --keep --yes settings.json` 会报参数错误）；路径含空格时按 shell 规则加引号。配置优先级为命令行参数 > `WINST_INSTALL_ROOT` / `WINST_PKG_DIR` 环境变量 > `config.json` > 默认值；`pkgDir` 另有一个优先于配置文件的规则：脚本同目录存在 `apps\` 时自动使用该目录。

## 预览边界

`--dry-run` 下，安装 / 更新 / 下载只展示计划，不下载软件包、不改动程序文件或系统项，也不写包缓存索引；卸载不执行删除，`bundle pack` 不复制文件。winst 自身安装的预览会明确拒绝执行。

普通展示按需刷新软件源；`--offline` / `--dry-run` 及安装预览不自动刷新。显式 `manifest add` / `manifest update` 可联网获取清单并解析条目，但不保存本次预览的清单正文、sidecar 或新增源配置。需要完全离线时加 `--offline`。

预览不等于文件系统只读：锁、配置 / 内置源初始化或自愈、损坏台账的安全备份仍可能写盘；同版本检测时仍可能补 `external` 登记或同步 installer 的实际安装路径。`repair --dry-run` 不保存修复后的台账和缓存索引。配置命令（`config set` / `config reset`）与设置菜单是显式配置操作，仍保存配置；修改路径时也可能创建目录。

## 单进程限制

共用数据目录（`WINST_HOME`，默认 `%USERPROFILE%\.winst`）或 Temp 目录的实例同时只能运行一个。如果提示 winst 已经在运行，可以查看正在运行的那一份 winst 的信息。本次启动以退出码 `1` 结束。

```
已经有一个 winst 正在运行，本次启动已退出。
正在运行的进程: PID 12345（启动于 2026-10-24T19:09:21）
```

如果几个 Windows 账户共用同一个软件安装文件夹，请错开安装、更新和卸载的时间，以免覆盖彼此的安装记录。

版本与帮助调用（`-v` / `--version` / `version`、`-h` / `--help` / `-?` / `help` / `?`）不抢锁；`WINST_NO_LOCK=1` 可手动跳过校验，但不应并发执行写操作。

锁文件因权限、只读卷或 IO 故障无法打开时，显示故障原因与锁路径，退出码为 `1`，不进入业务操作；共享冲突单独显示占用实例信息。

入口依次锁定 `<数据目录>\winst.lock` 与 `<Temp>\.winst-stage.lock`。其他实例可以读取锁文件中的进程信息。任一步加锁失败都会释放已取得的锁。两个锁一直持有到业务、交付与暂存清理结束。进程被强制关闭时，系统会释放锁。

## 命令

| 命令 | 说明 |
|---|---|
| `winst search <关键字> [<关键字>...]` | 搜索全部软件源 |
| `winst info <id> [--force]` | 查看某个软件的详情；`--force` 忽略版本信息有效期，只重新解析这一个 id |
| `winst install <id> [<id>...]` | 安装 / 更新软件 |
| `winst download <id> [<id>...]` | 只下载软件包，不安装 |
| `winst list [--installed\|--cached]` | 列出已安装软件 / 已下载的安装包 |
| `winst update [选项] [<id>...\|--all]` | 检查 / 执行更新 |
| `winst uninstall <id> [<id>...]` | 卸载软件 |
| `winst clean [<id>...]` | 清理安装包缓存 |
| `winst repair` | 扫描本机，重建安装台账 |
| `winst manifest add\|list\|update\|remove` | 管理在线软件源 |
| `winst bundle list\|edit\|install\|pack` | 安装清单与 U 盘套装 |
| `winst config get\|set\|reset\|list` | 配置管理 |
| `winst help [<命令>]` | 帮助 |
| `winst --version` / `-v` | 版本号 |

### search

```bat
winst search jdk
winst search jdk21 jdk25
```

匹配范围是 `id` / `name` / `description`，不区分大小写。多个关键字先用整串匹配，未命中再分别搜索并按 id 合并（OR）。

搜索只覆盖已解析（解析锁）的条目；零命中时会再按各源清单正文找一遍，命中就按需解析（远程源此时会重新取清单）后重搜，`--offline` / `--dry-run` 跳过这一步。最终仍无结果时统一提示「没有找到」——正文里没有、命中的条目解析失败，都是这一句（见[软件源排障](troubleshooting.md#软件源与清单)）。

### info

```bat
winst info jdk21
winst info jdk21 --force
```

显示各来源的可用版本、安装状态与位置、缓存状态与位置、条目类型与说明。

改完本地 `manifest.json` 后，用 `winst info <id> --force` 立即重新查版本。平时查到的版本信息默认保留 24 小时，可用 `manifestTTLHours` 调整。

### install / download

```bat
winst install <id>... [--force] [--overwrite] [--keep a,b] [--kill]
                       [--files-only|--system-items] [--source <名称>] [--yes]
winst install winst --from <winst.zip|目录> [--force]
winst download <id>...
```

- 软件源里的版本比已装版本新 → **直接按更新安装**，不需要 `--force`
- 版本相同 → 提示已是最新，不重装、不修改主程序文件；仍可能校对安装台账、登记外部安装或同步安装目录，有配套文件变化时更新这些文件
- 已装版本更高 → 拒绝降级，需 `--force`
- `--force`：强制安装 / 降级；`--overwrite`：绿色版重装时改用覆盖模式（不删旧目录）
- `--keep a,b`：临时指定清理模式下相对安装根目录的保留规则。例如 `--keep settings.ini,config/*.json` 保留根目录的 `settings.ini` 和 `config` 直属的 JSON 文件
- 使用 `--kill` 后，winst 会自动关闭能确认属于这个软件的进程。如果提示无法确认，请手动关闭软件后重试。
- `--files-only`：只替换文件，不写环境变量 / PATH；首次安装也不补这些系统项。已存在的快捷方式仍会校验并修正
- `--system-items`：完整处理系统项，覆盖 `updateFilesOnly` 配置；与 `--files-only` 同用时以 `--files-only` 为准（环境变量 / PATH 仍跳过）
- `--source <名称>` 只使用指定软件源。该源缺少目标条目、条目解析失败或没有可用安装计划时，该软件安装失败。
- `--from <路径>`：仅从本地 zip 或解压目录安装 winst 自身，不查软件源、不解析依赖、不联网

带值选项也支持 `--source=<名称>`、`--keep=<通配>`、`--from=<路径>`。软件声明依赖时会先处理未安装或可更新的依赖。

安装或更新时检测到运行中的进程，交互模式可选择结束进程、手动关闭后重新检测或取消。`installer` 类型另有 `i) 直接安装`，保留进程并把占用处理交给安装程序；`portable` / `file` 类型和卸载操作没有此选项。非交互模式仍需先关闭进程或显式使用 `--kill`。

`download` 与 `install` 对 `type: download` 条目等价：只解析来源、写入缓存，不解压、不安装、不写台账。

### list

```bat
winst list
winst list --cached
```

`list` 默认使用 `--installed`。`--installed` 与 `--cached` 不能同时使用。

菜单「已下载包」和 `winst list --cached` 每个软件显示一行。软件目录下有 `winst-download` 时，列表在该软件行标黄「下载中断」。即使首次下载尚未完成，也能从菜单进入该软件的详情。打开详情会核验可恢复的文件，完整的文件校验通过后移入缓存并登记。若仍需处理，`x` 会显示当前可重试的步骤：继续下载、重新下载、移入缓存、登记缓存或重新检查下载状态。按下后会先复查文件，再按最新状态处理。

`--installed` 的每条记录里，若本机与记录版本并存着更低版本（见 `docs\data-files.md` 的 `oldVersions`），会多出一行「还并存旧版本 x」。在“已装软件”详情页按 `o`，可以清理这个软件的旧版本。

### update

```bat
winst update [--check] [--download-only] [--force]
             [--files-only|--system-items] [--source <名称>] [<id>...|--all]
```

- `--check`：只报告（有可更新项时退出码 4）；不能与 `--download-only` 同用
- `--download-only`：只刷新缓存，不安装
- `--all`：全部已登记软件；不能与 id 列表或 `--source` 同用
- 未带 `--all` 也未带 id 时，`update` 作用于台账里全部已登记软件

从安装包读取版本的软件，远端主包已变化时会列入可更新项。检查成功时 `--check` 返回 4，执行 `--all` 时下载主包，核对版本后决定是否安装。主包比较无结论时只提示待确认。

更新检查和执行使用相同的选源规则。显式 `--source` 不可用时本条失败。自动选源优先采用版本已确认高于本机的来源，其次考虑包内取版且远端主包已变化的来源。同一优先级内优先使用安装时登记的来源。本机版本为空或 `unknown` 时，有可用计划会提示「本机版本未知」并提供按来源更新的入口；不能把未知版本当作更高版本。仅有较旧缓存包时不自动降级。

### uninstall

```bat
winst uninstall <id>... [--force] [--kill] [--yes]
```

- `--force`：找不到卸载程序时只移除登记；也用于跳过卸载命令
- 使用 `--kill` 后，winst 会自动关闭能确认属于这个软件的进程。如果提示无法确认，请手动关闭软件后重试。非交互卸载时，若目标程序仍在运行且未指定 `--kill`，卸载会报错。
- 非 winst 安装（`external`）若有卸载定义，按其定义卸载；没有卸载定义时只移除登记，不删除用户自行安装的程序文件
- `type: download` 没有安装记录，删除缓存请用 `winst clean <id>`

### clean

```bat
winst clean
winst clean <id> [<id>...]
```

不带 id 时清理各软件的旧版本安装包，指定 id 时删除所选软件的全部已下载安装包。

`clean` 的非法 id 或缓存不存在返回 `1`，实际删除失败返回 `3`。保留目录名 `manifests`、`.winst-locks` 及其大小写变体不能清理。

### repair

```bat
winst repair
```

扫描安装根目录、注册表卸载项与 Appx 记录，重建 / 校对 `state.json`，并在需要时校对缓存索引 `winst.json`。不删除软件文件，不修改环境变量、PATH 或快捷方式；目录缺失的台账条目只报告、不删除。

### manifest

```bat
winst manifest add <仓库|地址>
winst manifest list
winst manifest update [<名称>...|--all]
winst manifest remove <名称>
```

只支持 GitHub 仓库源。`add` 接受 `用户名/仓库`、仓库页地址或清单 raw 地址，添加时会实际拉取并校验清单。内置源 `dsx42/winst-manifest` 与本地源 `local` 不能被添加或删除。`update` 可指定多个名称，不带名称或带 `--all` 时刷新全部源；名称不能与 `--all` 同用，更新不能与 `--offline` 同用。删除预览与执行使用相同校验，不存在源和保留源均拒绝。

### bundle

```bat
winst bundle list [<file>]
winst bundle edit [<file>]
winst bundle install [<file>] [--skip-existing]
winst bundle pack <清单> <目标目录> [--skip-missing]
```

第一次打包时，请新建一个空文件夹存放离线安装文件。下次打包到同一位置时，原来的 `Modules` 文件夹和 `LICENSE` 文件会被替换。

安装清单每行写 `id` 或 `id==版本`。软件 id 不能以 `#` 开头。版本号可以，例如 `demo==#release`。id 和版本号都不能含 `==`、控制字符或首尾空白，否则保存时会报错并保留旧文件。

清单目录优先使用脚本同目录下已有的 `lists\`，否则使用 `<数据目录>\lists\`。`bundle install` 不带文件参数时默认使用该目录下的 `setup.list`；`bundle list` 不带文件列出全部清单，`bundle edit` 不带文件时交互选择清单。文件名按该目录解析并自动补 `.list` 后缀；显式路径也必须位于此目录内。套件中的清单名不是 `setup.list` 时，用 `bundle install <清单名>` 或在菜单中选择该清单。

- `bundle list` 不带文件时列出全部清单，带文件时显示内容与状态
- `bundle edit` 进入交互式编辑
- `bundle install --skip-existing` 跳过已登记的条目（任意版本）。在目标机执行 `winst.cmd bundle install <清单名> --offline`，按套件登记的来源和缓存版本安装。`id==版本` 与实际缓存包比较，版本不同会显示两者，读不到时提示缓存包版本待确认。主包缓存版本与解析锁版本不同时，安装步骤须能与实际缓存版本对应。无法取得匹配计划时报告两个版本并停止安装该软件。使用 `setup.list` 时可以省略清单名。缺包或校验失败会报告错误。
- `bundle list` 显示无法解析的清单行；`bundle install` 与 `bundle pack` 遇到坏行返回 `1`，修正后才能执行。
- `bundle pack` 按 `7-Zip-CLI`、`FluxDown-CLI`、`winst` 开头收包，其余条目按传递依赖先于本体的顺序收集。目标 `.list` 使用相同顺序并保留固定版本。若目标 `.list` 与输入清单是同一路径，打包和 `--dry-run` 均在刷新来源、补包或写入目标前报错。联网制作会刷新所需来源，检查并下载缺失或需要更新的包，再核对必需文件及声明摘要后制作套件。刷新、下载、校验或依赖解析失败时返回 `1`。
- `bundle pack --skip-missing` 按本地缓存制作，列出并跳过缺包项。此模式不确认包是最新版本。制作时指定 `--offline` 需要同时指定 `--skip-missing`，预览除外。

### config

```bat
winst config list
winst config get <key>
winst config set <key> <value>
winst config reset proxy
winst config set fluxdownToken
winst config reset fluxdownToken
```

不带子命令等价于 `config list`。`set` 会校验并转换布尔、数字等配置值，写入 `<数据目录>\config.json`。`reset proxy` 清除 winst 显式代理；设置菜单的代理项输入 `-` 执行相同操作，回车仍为取消。HTTP 默认请求继承系统代理/PAC，`proxyMode=off` 不强制禁用系统代理。配置项见 [data-files.md](data-files.md#configjson)。

`config set fluxdownApi <地址>` 设置本机管理服务根地址。`config set fluxdownToken` 单独提示隐藏输入 Token。`config reset fluxdownApi` 或 `config reset fluxdownToken` 清除对应的 winst 配置。设置菜单也支持更换和清除 Token。`config list` 和 `get` 显示实际生效的地址，Token 仅显示设置状态。

## 退出码

| 码 | 含义 |
|---|---|
| `0` | 成功 / 用户取消 / 菜单正常返回 |
| `1` | 参数错误、要求确切 id 的操作找不到目标、内部错误、已有一个 winst 正在运行；`search` 成功但零命中为 `0` |
| `2` | 网络失败（`install` / `update` / `manifest update`；`manifest add` 拉取清单失败按 `1` 返回） |
| `3` | 安装 / 卸载 / 校验失败 |
| `4` | `update --check` 检测到可更新项（未执行更新） |

批量安装、下载与 `bundle install` 按失败类型返回：网络失败 `2`，否则有执行失败返回 `3`，否则有缺失目标或清单问题返回 `1`；已有成功项不会覆盖失败。软件源刷新失败时仍可展示缓存，`install`、`download`、`bundle install` 和 `update` 均保留刷新失败状态。`update` 与 `update --check` 逐项汇总，某项异常后继续处理其余软件。有网络错误时返回 `2`，其次是执行或校验失败 `3`，再次是内部异常、刷新失败或指定目标全部未安装 `1`。检查成功且有可更新项时返回 `4`。`search`、`info` 展示缓存时会提示刷新错误。`clean` 有文件删除失败返回 `3`，预览不删文件。

批量卸载有执行失败返回 `3`，否则有参数失败返回 `1`；全部成功或取消返回 `0`。`bundle edit` 保存失败返回 `1`；`bundle install` 的正常取消单独统计，不作为安装失败。未知、不适用、缺值参数和超出命令允许数量的位置参数返回 `1`。

## 交互菜单

不带参数运行进入主菜单：

```
 1) 安装软件        搜索并安装，支持一次装多个
 2) 检查更新        检查有没有新版本，并帮你更新
 3) 卸载软件        从电脑上移除已安装的软件
 4) 已装软件        查看已安装的软件，可更新/卸载
 5) 已下载包        查看下载好的安装包，可安装/更新/删除
 6) 软件列表        软件源里的全部软件，可安装/更新/卸载/删除安装包
 7) 一键安装        按安装清单批量安装（重装系统后使用）
 8) 高级功能        软件源、安装清单、U盘安装包
 0) 设置            安装位置、安装包位置、代理等
 q) 退出
```

- 高级功能：1 管理软件源、2 管理安装清单、3 制作 U 盘安装包
- 软件列表、已装软件、已下载包及安装确认详情均可输入 `s` 刷新这个软件条目的软件源：忽略条目有效期，重新读取各源清单并重新解析当前 id；其它软件保留已有解析结果，清单中已删除的条目会清退。列表详情操作后重新载入列表；安装确认详情刷新后保留所选来源，按需解析新计划中尚未缓存的依赖及其传递依赖，再重新展示版本与依赖并再次确认；来源已移除或不可用时明确报错。`--offline` / `--dry-run` 下提示后跳过；非交互详情使用 `winst info <id> --force`。
- 「已装软件」详情：`u` 按设置的更新方式更新、`c` 单独选更新方式与来源（默认来源与 `update --check` 一致，列为可更新时显示这两项）、`o` 清理本机并存的旧版本（只有检测到多个版本时才出现）、`d` 卸载、`r` 重新检测版本
- 「检查更新」按「设置 → 软件源刷新间隔」刷新已装软件的版本信息。结果页输入 `s` 可立即刷新这些软件的来源并重新检查，即使当前没有可更新项也能使用。该操作在在线模式下提供，预览模式隐藏。刷新失败时，按现有缓存显示结果并提示远端检查未完成。输入编号可选中软件更新，`u` 更新全部可更新项，回车或 `b` 返回。更新后回到结果页，显示本轮成功和失败的数量，以及仍可更新的软件。
- 管理软件源：编号进入详情，`r` 刷新、`d` 删除（内置源与本地清单不可删）；直接输入 GitHub 仓库或清单地址可添加，`c` 从剪贴板读取地址，`a` 刷新全部
- 管理安装清单：编号查看后可编辑或删除；直接输入文件名可新建或编辑
- 设置：安装位置、安装包位置、代理、代理模式、FluxDown 管理地址与 Token、下载后清理旧包、软件源刷新间隔、更新方式
- 卸载选择页支持多选（如 `1 3 5`），按 `b` 返回，`q` 退出。已装软件、缓存和软件列表默认单选。
- 安装清单编辑页也支持多选。回车保存，`c` 放弃编辑，`q` 退出。输入 `b` 会按关键词 `b` 搜索。

软件列表、搜索结果、列表详情与安装确认详情分别显示「已下载附件」与「已安装附件」。有独立版本时显示版本号，并按附件 compare 展示已有的 ETag、修改时间、字节大小或校验摘要；没有记录的项不显示。下载信息取自缓存索引，安装信息取自落位快照。

高级功能和设置菜单支持按回车或 b 返回上一层；q 退出。

通过 `winst.cmd` 调用时，百分号按 cmd 的环境变量展开规则处理。需要保留字面百分号时，可直接使用 `powershell -File winst.ps1`，并按调用 shell 的规则转义。交互选择遇到重定向输入结束（EOF）按返回处理。
