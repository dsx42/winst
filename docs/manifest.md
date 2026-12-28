# 软件源与清单

本文是第三方编写软件源的完整参考：字段、枚举取值与约束对应 winst 的实际解析逻辑，写错时 `manifest` 刷新 / 安装会给出明确报错。

## 按安装动作选择最小条目

先选 `type`，再独立选择 `source.kind`：软件发布在 GitHub 不代表它必须解压，下载文件扩展名也不决定条目类型。

| 需要做什么 | `type` | 再补哪些字段 |
|---|---|---|
| 解压到 winst 管理的目录 | `portable` | 主程序 `mainExe`，需要保留的用户文件写 `keep` |
| 运行厂商安装器或安装应用包 | `installer` | 厂商需要时写 `installArgs`；默认从注册表检测，应用包显式配置 `detect` |
| 复制一个程序或数据文件 | `file` | 主程序自动取下载文件；需要时配置快捷方式或 PATH |
| 只保存软件包 | `download` | 不填写安装、版本检测与卸载字段 |

以下均是完整条目对象，可放入 catalog 的 `apps` 数组，也可单独保存为本地清单。`example.com` 地址用于展示结构，实际使用时替换为软件发布者提供的地址。

绿色压缩包：显式选择 `fileVersion` 后，检测路径默认取 `mainExe`；省略 `detect` 则不自动开启检测。

```json
{
  "id": "DemoPortable",
  "type": "portable",
  "source": {
    "kind": "direct",
    "version": {"value": "1.2.3"},
    "files": [{"url": "https://example.com/demo-1.2.3.zip"}]
  },
  "mainExe": "demo.exe",
  "detect": {"method": "fileVersion"}
}
```

厂商安装器：静默参数由具体安装器决定，不在通用模板中猜测。

```json
{
  "id": "DemoInstaller",
  "name": "Demo Installer",
  "type": "installer",
  "source": {
    "kind": "direct",
    "version": {"value": "1.2.3"},
    "files": [{"url": "https://example.com/demo-setup-1.2.3.exe"}]
  }
}
```

单文件程序：不填写 `mainExe`；需要加入 PATH 时使用明确的路径数组。

```json
{
  "id": "DemoFile",
  "type": "file",
  "source": {
    "kind": "direct",
    "version": {"value": "1.2.3"},
    "files": [{"url": "https://example.com/demo.exe"}]
  },
  "addToPath": ["{installDir}"],
  "detect": {"method": "fileVersion"}
}
```

仅下载的软件包：

```json
{
  "id": "DemoDownload",
  "type": "download",
  "source": {
    "kind": "direct",
    "version": {"value": "1.2.3"},
    "files": [{"url": "https://example.com/demo-1.2.3.iso"}]
  }
}
```

| 发布者提供什么 | 优先选择的 `source.kind` | 阅读位置 |
|---|---|---|
| 官方 JSON / YAML / XML 版本元数据，含平台与架构字段 | `json` / `yaml` / `xml` | 先筛选目标平台与正式版本，再定位文件 |
| GitHub Releases 资产 | `github` | 通常只需 `repo` 与文件名匹配规则，版本默认取 tag |
| 目录索引 | `listing` | 版本候选从 `indexUrl` 获取，文件使用地址模板 |
| 固定下载地址，版本来自单独接口、响应头或已知常量 | `direct` | 版本规则集中写在 `source.version` |
| 下载网页或需点击的按钮 | `page` | 用 `link` / `click` 定位下载地址 |
| 磁力链接 | `magnet` | 用文件名中的版本识别规则 |

先确认官方元数据能区分目标平台、架构与正式版本；无法使用时再从下载页面提取。复杂来源的规则见下文，不需要在每条清单中重复默认值或空数组。

## 软件源

软件目录的条目来自下列软件源。同一 id 可以出现在多个源中，各源独立解析，安装、下载和更新可用 `--source` 指定来源。首次安装自动选源时优先使用本地清单，其次是内置源，最后按添加顺序选择自定义源。已有安装记录时还会考虑可更新版本，详见 [CLI 命令](cli.md)。从本地包安装 winst 自身不需要软件源。

| 来源 | 名称 | 位置 | 配置 |
|---|---|---|---|
| 本地清单 | `local` | 脚本同目录 `manifest.json`、脚本同目录 `manifests\*.json`、`<pkgDir>\manifests\*.json` | 不需要，自动识别 |
| 内置源 | `dsx42/winst-manifest` | 独立的清单仓库，固定 `raw.githubusercontent.com` 地址，该仓库没有 release | 自动就位，不可删除 |
| 自定义源 | `用户名/仓库` | `manifest add` 添加，列表存在 `<pkgDir>\manifests\sources.json` | 需显式添加 |

- 上表的本地文件按列出的路径顺序合并，目录内按文件名排序，排除 `*.meta.json` 和 `sources.json`。同一 id 区分大小写，重复时保留最先读到的定义并提示。增删文件后需重新启动 winst 以更新文件列表。
- 远程源只支持 GitHub。`manifest add` 接受 `用户名/仓库` 或仓库主页，读取默认分支根目录的 `manifest.json`。也可以用 `/tree/<分支>/<目录>` 指定清单所在目录，或用 `/blob/<分支>/<文件>`、`raw.githubusercontent.com` 地址指定文件。
- 清单读不到或根结构无效时添加失败。单个软件解析失败仍可添加该源，添加后请核对可用条目。
- 源列表与清单缓存都存在 `<pkgDir>\manifests\` 下：多台机器共用同一 `pkgDir` 时，源配置一并共享

## 调试本地清单

修改本地清单（`local`）后可以直接使用。每款软件的版本信息默认保留 24 小时，可用 `manifestTTLHours` 调整。
有效期内的 id 直接沿用解析锁里的旧值，改完清单立刻查看可能还是旧结果。按下面的顺序验证：

| 目的 | 命令 |
|---|---|
| 只重新解析一个 id（忽略有效期） | `winst info <id> --force` |
| 整源重解析，逐条打印每个条目的版本与错误 | `winst manifest update local` |
| 看安装计划（下载地址、校验方式、解压、系统项、版本检测） | `winst install <id> --dry-run` |

- `info <id> --force` 只解析这一个 id，但仍按 `-Force` 的既有语义重新读取全部软件源的清单本体；本地清单正文只从文件读取；条目解析仍会按 source.kind 抓取网页 / API、探测下载地址，可能联网。
- 安装预览不会自动刷新软件源：先跑上面任一条取得解析结果，否则冷缓存下会提示「软件源里没有找到」。显式软件源预览的联网和写入边界见 [CLI 预览边界](cli.md#预览边界)。
- 解析结果写在 `<pkgDir>\manifests\local.meta.json` 的 `apps` 数组里。核对 `ok`、`error`、`version` 和 `download.files` 时也要检查 `lastResolveError`。本次解析失败但保留上次成功结果时，`ok` 仍为 `true`，本次错误写入 `lastResolveError` 和 `notes`。
- `--offline` 会跳过所有刷新（`manifest update` 直接拒绝执行），调试本地清单时不要加。

## 清单文件格式

标准格式是 catalog 包裹结构：

```json
{
  "_manifestVersion": "2026.10.20",
  "apps": [
    {
      "id": "DemoDownload",
      "type": "download",
      "source": {
        "kind": "direct",
        "version": {"value": "1.2.3"},
        "files": [{"url": "https://example.com/demo-1.2.3.zip"}]
      }
    }
  ]
}
```

清单也兼容顶层数组 `[ {...} ]`、顶层单条目对象（含 `id`）。本地与远程正文均校验根结构与条目对象，`apps` 必须是数组，数组内每项必须含 `id`；空数组及 `{"apps":[]}` 表示空清单。错误对象、标量及其它结构明确报错，保留既有正文缓存与解析锁。

- **纯 JSON**：清单文件与本文 JSON 示例均不写注释
- 请保存为 UTF-8，带不带 BOM 均可。本地文件的 UTF-8 格式有错时会报错。从网上下载的清单也可以按服务器指定的编码读取。
- winst 生成或改写的清单缓存和 `.list` 使用 UTF-8 无 BOM。`bundle pack` 原样复制本地软件源清单，按收包顺序生成目标 `.list`
- `_manifestVersion` 标记清单版本。合并本地文件时取最高值，软件本身的版本由各条目的版本规则决定。

## 写法与校验约定

推荐把来源版本规则集中写为 `source.version`，每个下载文件的摘要规则集中写为 `source.files[].checksum`，卸载参数写为 `uninstall.args`。解析锁、安装台账中的内部字段不能直接复制到清单。

- 条目及 `source`、`source.version`、`files[]`、`checksum`、`follow`、页面条件、`detect`、`shortcuts`、`uninstall`、复制规则、命令对象中的未知字段会报「不支持字段」，不会静默忽略拼写错误。`env` 的环境变量名、`match` 的接口字段名和 `restoreOnUpdate.list.where` 的筛选路径由作者指定。
- 声明为字符串的字段不能用数字、对象或 JSON `null` 代替。`version.key` 在 XML 中额外接受非空字符串数组；`version.between` 使用至多两个字符串组成的数组，空数组仅在允许该字段的来源和取版方式中按未配置处理；不适用位置仍报错。
- 布尔字段推荐使用 JSON `true` / `false`。`source.thenPasteUrl` 只接受这两个布尔值。`stripTopDir` 和 `addToPath` 另按下文的路径规则处理。其余布尔字段兼容 `"true"` / `"false"` / `"1"` / `"0"` / `"yes"` / `"no"` / `"on"` / `"off"` 及数字 `1` / `0`，不区分大小写，无法识别的值报错。
- 在适用的条目类型中，`postInstallCopy` 的每项必须有非空 `from` 与 `to`，`postInstall` / `uninstall.commands` 的每项必须有非空 `exe`。省略整个功能或写空数组表示不用它，填写不完整的规则会报出字段路径与下标。
- `source.version` 与任一分散的来源版本字段或根级 `version` 不能混写；同一文件的 `checksum` 与旧 `hash*` 字段不能混写；`uninstall.args` 与根级 `uninstallArgs` 不能混写。字段对应关系见「兼容字段对照」。

## 通用匹配规则

清单提供的正则匹配、版本 / 摘要提取和 `versionRewrite` 正则替换，每次执行限时 1 秒；超时报出规则及执行用途，本次解析或检测失败，不按普通未匹配继续处理。

`source.files[].file`、`source.files[0].checksum.fileMatch`、`source.version.filter`、`source.follow.versionFilter`、`source.files[].versionFilter`、页面链接条件中的 `href`、`detect.name` 和 `uninstall.name` 使用同一套匹配规则。它们接受以下全部写法：

| 写法 | 匹配方式 |
|---|---|
| 普通文本或通配 | 默认写法，整串匹配且区分大小写；`*` 匹配任意多个字符，`?` 匹配单个字符，反斜杠转义下一个字符，其余字符按字面量处理 |
| `re:<正则>` | 直接使用自定义正则，默认区分大小写；需要完整匹配时自行写出首尾边界，需要忽略大小写时使用正则选项 `(?i)`；正则无法编译时规则报错 |
| `product:<产品名列表>` | 预置的完整产品名称匹配器；接受列出的任一产品名，以及产品名后可选的空白和数字点分版本后缀；产品名按字面量处理且区分大小写，不把 `*`、`?` 或正则元字符当成特殊语法 |
| `preset:stable` | 预置的正式版本格式匹配器；数字主体必须是 2～4 个由点分隔的 ASCII 数字段，可带一个紧贴数字的 `v` / `V` 前缀，首尾允许 .NET 正则 `\s` 匹配的空白（含空格、制表符和换行）；例如 `160.0`、`10.0.1`、`1.2.3.4`、`v2026.11.11` 和带首尾空格的 `V2026.11.11` 均匹配。不接受单段或超过四段的版本、重复前缀、版本内部空白、任何后缀（包括 `b1`、`-rc.1`、`esr`、`+build`） |

`re:`、`product:` 和 `preset:` 前缀不区分大小写，前面可以有空白；未使用这些前缀时按通配处理。`preset:` 后的名称去掉首尾空白后只接受 `stable`，名称不区分大小写；其它名称报「不认识的预置匹配规则」。`preset:stable` 只检查文本格式，不查询发布状态，适用于上述所有使用通用匹配规则的位置。页面条件的 `class` / `id` / `text`、文件系统路径通配、摘要格式 `checksum.format` 与版本识别器分别使用各自的规则，不使用此匹配器。

`product:` 后用 `|` 分隔产品别名，每个别名会去掉首尾空白。示例 `product:微信|WeChat|Weixin` 接受「微信」「WeChat」「Weixin」「微信 4.2.0」，不接受「企业微信」「WeChat Work」「微信测试版」。版本后缀是至少一个空白字符，后接一个或多个以点分隔的数字段，如 `4`、`4.2.0`；版本前后不能额外夹带其它文字。`product:` 后没有名称、连续 `||`、末尾 `|` 或仅含空白的别名，均报「product: 预置规则的产品名不能为空」。`|` 只作分隔，名称自身含此字符时应使用 `re:` 自定义规则。

微信的注册表匹配示例见[版本检测](#版本检测detect)。

## 条目字段

| 字段 | 默认值 | 说明 |
|---|---|---|
| `id` | 必填 | 单层目录名，**区分大小写**；但不允许与现有台账、缓存或目录中的 id 仅大小写不同，冲突时报错且不覆盖已有身份；不能为空、`.` / `..`、首尾空白、尾点、控制字符、Windows 文件名非法字符、保留设备名或超过 100 字符。避免以 `-` 开头，`info`、`install`、`update`、`uninstall` 等命令会将它当作选项。绿色版安装目录 = `<installRoot>\<id>`，包目录 = `<pkgDir>\<id>` |
| `name` | `= id` | 显示名；`installer` 未声明 `detect.name` 时也用它生成注册表匹配规则 |
| `description` | 空 | 一句话说明，参与 `search` 的关键字匹配 |
| `homepage` | 空 | 作者提供的项目主页元数据，接受字符串；不参与下载定位、版本检测或安装决策 |
| `type` | 必填 | 见下方「条目类型」 |
| `group` | 空 | 展示分组，列表里同组聚拢并打分组标题；不参与版本比较与安装流程 |
| `dependencies` | `[]` | 依赖 id 列表；安装 / 更新前先处理「未装 / 可更新」的依赖；卸载时提示但不拦截；`download` 条目不参与 |
| `version` | 不填写 | 固定版本的兼容字段，只能用于 `direct`；推荐 `source.version.value`。不能与 `source.version` 或动态取版规则混写 |
| `source` | 必填 | 下载来源定义，见「下载来源」 |
| `stripTopDir` | `true` | `portable` 的主包解压规则，或 `installer` 声明 `installerExe` 时的外层包解压规则。`true` 剥掉唯一顶层目录，`false` 保留原布局。字符串选取包内相对路径，可用 `*` / `?` 通配（见「解压配置怎么选」）。目录取内容，文件按解析后的扩展名决定是否再解一层，其余文件取自身。路径不存在即报错，含通配时须恰好命中一项 |
| `extractFiles` | `[]` | 仅 `portable`。有有效条目时优先于 `stripTopDir`。每条可用 `*` / `?` 通配，须恰好命中一项。选中单目录直接取其内容，单文件或多个路径集中到 `.winst-layout`。指定路径不存在时报错 |
| `portableMode` | `clean` | 仅 `portable`。省略或空字符串按 `clean`，其它值必须是 `clean` 或 `overwrite`，写错报「不支持的 portableMode」。两种模式都在 Temp 的 `.winst-stage` 解压并选择交付目录，允许空目录。交付源和目标按普通目录树处理，省略逐项属性检查，按复制命令结果判定成功。`clean` 在整理 `keep` 前检查进程工作目录和 PowerShell 当前文件系统位置。任一位于安装目标的子目录即报错。命中的 `keep` 先复制到暂存。任一工作目录等于目标时清空根目录并复制新内容，均在目标之外时整删旧目录并整树复制。`overwrite` 合并覆盖，保留仅在旧目录中存在的文件。删旧失败即停止，删旧或复制失败可能留下不完整安装目录 |
| `keep` | `[]` | 字符串数组，仅 `portable` 的 `clean` 模式使用。每条规则是相对于旧安装根目录的路径或通配模式，每个路径段最长 255 个 UTF-16 代码单元。带根路径（包括单独的 `/` 或 `\`）、含上级目录段（`..`）或路径段超长的规则均报错。`settings.ini`、`data/` 和 `*.ini` 只匹配根目录直属项；`config/settings.ini` 指定子目录中的文件。`*` 和 `?` 分别匹配单层内的任意多个字符和单个字符，`**` 可以跨目录，例如 `**/settings.ini` 匹配各级子目录中的同名项。路径不存在或通配无命中时跳过。命中文件按相对路径保留，命中目录整树复制，旧文件覆盖新版同名文件。`overwrite` 忽略此字段 |
| `mainExe` | 空 | 仅 `portable`：主程序相对路径（快捷方式目标、进程检测、`cliVersion` 入口）；`file` 的主程序自动取主包落位文件 |
| `addToPath` | `[]` | `portable` / `file` 加入 PATH 的路径；布尔 `true` 或字符串 `"true"` 表示安装目录本身；字符串 `"false"` / `"0"` / `"no"` / `"off"` 会被忽略 |
| `env` | `{}` | `portable` / `file` 的环境变量；必须为对象，值必须为字符串；`{installDir}` 展开为实际安装目录，`%VAR%` 原样写入；作用域按安装目录自动判定（`%USERPROFILE%` 下 → User，否则 Machine） |
| `shortcuts` | 均为 `false` | `portable` / `file` 的 `desktop` / `startMenu`，目标为主程序；主程序是 `.ps1` 时自动生成同名 `.cmd` 启动器 |
| `postInstallCopy` | `[]` | `portable` / `file`：安装目录内复制 / 改名（`move: true` 为移动），`from` / `to` 均为相对路径，`from` 支持 `*` / `?` 通配；缺少或空白 `from` / `to` 时报含规则下标的字段错误；`from` 无命中或命中多个即报错；移动文件到 `.exe` 路径时，来源扩展名须为 `.exe` |
| `postInstall` | `[]` | `portable` / `file`：安装后执行的命令。填写方式和成功退出码见[命令条目](#命令条目) |
| `restoreOnUpdate` | 不启用 | 仅 `portable`，更新或重装时查询原有软件包并在 `postInstall` 后恢复，见[更新后恢复软件包](#更新后恢复软件包restoreonupdate) |
| `installArgs` | 空 | 仅 `installer`。普通安装程序按模板展开参数，MSI 在 `/i <包路径> TARGETDIR=<安装目录> /qn` 后追加参数。应用包安装不传这些参数。含未闭合双引号或控制字符时清单报错 |
| `uninstallArgs` | 空 | `uninstall.args` 的根级兼容写法；不能与 `uninstall.args` 同写；应用包卸载不使用它 |
| `installerExe` | 空 | 仅 `installer`：主包是压缩包时，先解压再运行包内这个安装程序（支持 `{version}` 与 `*` / `?`）；无命中或命中多个即报错；声明它时 `stripTopDir` 表示外层包的解压规则。如果 ZIP 里装的是 MSIX，在 `detect` 里把 `method` 写成 `"appx"`，把 `name` 写成应用包名。这样卸载时才能找到它。 |
| `processes` | `[]` | 进程名列表，见表后的「进程占用检测」；`download` 不安装，无需声明 |
| `uninstall` | 空 | 卸载定义，见「卸载定义」；`download` 不使用 |
| `detect` | `installer` → `registry`，其余 → `none`；省略对象、空对象和缺省 / 空 `method` 使用同一默认；关闭检测需显式 `method: "none"` | 已装版本检测，见「版本检测」；`download` 强制为 `none` |

**不同类型忽略的字段**：

- `installer` 忽略 `stripTopDir`（除非声明了 `installerExe`）、`portableMode`、`keep`、`mainExe`、`addToPath`、`env`、`shortcuts`、`postInstallCopy`、`postInstall`、`restoreOnUpdate`，这些字段有值时会记录提示。`extractFiles` 也不生效。
- `download` 只保留下载来源与公共元数据；忽略全部安装、进程检测、系统设置、版本检测和卸载字段（`processes` / `stripTopDir` / `extractFiles` / `portableMode` / `keep` / `mainExe` / `addToPath` / `env` / `shortcuts` / `postInstallCopy` / `postInstall` / `restoreOnUpdate` / `installArgs` / `uninstall.args` / `installerExe` / `detect` / `uninstall`）。仅下载的软件也会检查 `env` 里的值是不是文本。`postInstallCopy` 不用于这类软件，只填 `from` 也可能通过检查。
- `file` 忽略 `stripTopDir`、`extractFiles`、`portableMode`、`keep`、`restoreOnUpdate` 和 `mainExe`。主程序 = 主包落位文件；`postInstallCopy` 中与主包文件名完全一致的 `from` 且 `move: true` 时，主程序取该规则的完整相对路径 `to`（如 `bin/tool.exe`），保留子目录；仅复制不改变主程序。

### 解压配置怎么选

| 目标动作 | 主包配置 | 行为 |
|---|---|---|
| 解压并去掉唯一顶层目录 | 省略 `stripTopDir`，或填写 `true` | 没有唯一顶层目录时保留原布局 |
| 保留包内完整布局 | `stripTopDir: false` | 不去顶层目录 |
| 只取一个目录的内容或一个普通文件 | `stripTopDir` 写包内相对路径字符串 | 路径不存在时报错；目录取内容，文件取自身 |
| 取包内位置会变的那个目录（如带版本号的目录） | `stripTopDir` 写带通配的相对路径，如 `"app-64.7z\\versions\\*\\"` | 通配段按目录条目名匹配（不区分大小写），**必须恰好命中一项**；命中多项或零项即报错，不按顺序取第一个 |
| 先解出内层压缩包，再解开它 | `stripTopDir` 写内层压缩包相对路径 | 选中现存文件且扩展名为 `.7z`、`.zip`、`.tar`、`.gz`、`.tgz`、`.xz`、`.bz2`、`.rar` 或 `.cab` 时再解一层，大小写均可。`"inner.zip/"` 与 `"inner.zip"` 选中同一项。若该项是目录，则取目录内容 |
| 穿过内层压缩包，取它里面的目录 | `stripTopDir` 写「内层压缩包路径 + 包内路径」，如 `"$PLUGINSDIR\\app-64.7z\\versions\\*\\"` | 逐段解析时遇到内层压缩包就解开它，再在解开的目录里解析剩余段（可嵌套，最多 8 层）。包内路径同样支持通配 |
| 选择多个文件或目录 | `extractFiles` 写相对路径数组 | 仅 portable；覆盖 `stripTopDir`，目录取内容，文件取自身；不会把选中的压缩文件再自动解开 |

`stripTopDir` 与 `extractFiles` 的字符串写法都支持 `*` 与 `?`：`?` 匹配单个字符，`*` 匹配任意多个字符，其余字符按字面量处理。通配只在单个路径段内生效（不跨目录分隔符）；含 `[` / `]`、控制字符、绝对路径或上级目录段 `..` 的写法一律报错。通配命中由**包内实际条目**决定，因此不能用于判断「包里有几个候选」——多命中即报错，需要精确到唯一一项时改写更具体的路径或改用 `extractFiles` 逐条声明。通配命中的项若是目录，取其内容；命中的若是内层压缩包，按上表「先解出内层压缩包」处理。

`stripTopDir` 接受布尔值或字符串。空字符串沿用默认值，字符串 `"true"` / `"false"` 按布尔值处理，其它非空字符串按路径处理，不能填数字。内层压缩包是路径最后一段时，解开后的目录即交付目录。

`extractFiles` 非空时不必再写 `stripTopDir`。配套文件使用自己的 `extract: true`、`dest` 与 `stripTopDir`，其剥顶层默认是 `false`，不会继承主包的默认 `true`。路径选择与数据保留是两件事：`portableMode` / `keep` 决定如何处理旧安装目录。

展开内层压缩包时，外层包根目录须留出 `.winst-inner`（逐层穿过内层包时依次为 `.winst-inner2`…）。选中单个普通文件或合并多个路径时须留出 `.winst-layout`。相应工作目录已被包内文件或目录占用时报告名称冲突。[安装流程](install-flows.md#2-主包与配套文件落位)

### 进程占用检测

`processes` 写可执行文件名（通常含 `.exe`），匹配时去掉扩展名且不区分大小写；空项不产生匹配。它补充安装目录归属检测，主要用于 `installer` 无法从系统记录解析安装目录的情况；`portable` / `file` 也可声明：

1. 先按可执行文件路径是否位于该软件安装目录判定；路径确认的进程可在用户选择结束后自动结束。
2. 未被路径命中时，再按 `processes` 声明的名字匹配。仅按名字不能确认归属，即使与主程序同名，也不会自动结束。
3. 仅按名字命中但不能确认归属的进程会列出并要求用户手动关闭；`--kill` 和交互式“结束进程”都不会自动结束它们，以避免误杀同名或共享运行时进程。
4. 路径不可见且未命中 `processes` 时，只有进程名与主程序相同才会作为候选，且不属于可自动结束的一组。
5. 安装 / 更新 `installer` 时，交互提示提供「直接安装」：保留运行中的进程并继续执行安装器，由安装器处理占用；只按名字命中、无法确认归属的进程也允许这样继续。卸载以及 `portable` / `file` 的安装 / 更新没有这个选项；`--yes`、`--kill` 和输入重定向不会自动选择它。
6. 未选择「直接安装」时，结束进程或用户回答之后都重新检测，判定只看重新检测的结果：进程已经不在了就直接继续。「不能自动结束」的进程在重新检测仍命中时中止；结束进程失败在 `--kill` 下立即中止，交互模式下重新提示（最多 5 轮）。

软件 id 禁止使用保留包目录名 `manifests`、`.winst-locks` 及其大小写变体，清单解析、缓存规划与删除入口均拒绝。

## 条目类型

| `type` | 安装动作 | 卸载动作 | 说明 |
|---|---|---|---|
| `portable` | 解压主包到 `<installRoot>\<id>`，按 `portableMode` / `keep` / `stripTopDir` / `extractFiles` 落地 | `portable-dir`（删目录 + 回收系统项） | 绝大多数绿色版软件 |
| `installer` | 运行安装程序；主包是 `.msix` / `.msixbundle` / `.appx` / `.appxbundle` 时改用 `Add-AppxPackage` | `registry`（跑官方卸载器）；应用包为 `appx` | 安装位置由安装程序决定，安装后回读系统记录 |
| `file` | 把主包复制到 `<installRoot>\<id>`（临时文件 + 原子替换） | `portable-dir` | 单文件绿色版（`.exe` / `.ps1` / `.jar` 等，与格式无关） |
| `download` | 只把包存到 `<pkgDir>\<id>`，不安装、不写台账 | 不适用（用 `clean` 删包） | 「仅下载软件包」类条目 |

`exe` 与 `file` 同义；读取时统一归一化为 `file`。

## 来源版本对象（`source.version`）

整个对象可在使用来源默认取版方式时省略，例如 GitHub 默认使用 tag。对象中的字段只允许用于实际读取它们的来源和取版方式；不适用的组合报错。`follow`、`detect`、`files[]` 独立版本以及 `version.package` 内部的字段名保持各自说明中的写法。

| 字段 | 默认 | 适用范围与约束 |
|---|---|---|
| `value` | 无 | 固定版本字符串，仅 `direct`；非空，只能搭配 `rewrite`，不能与动态取版字段同写 |
| `from` | github 为 `tag`；page 为 `url` | `direct` / `github` / `page` 的版本来源，枚举见下一节；listing / json / yaml / xml / magnet 禁止声明 |
| `url` | 无 | direct 的 `from: page` 使用的版本页；direct / page 的 `from: header`、`json` 或 `yaml` 使用的独立版本地址。page 下载页始终写 `source.pageUrl` |
| `header` | 无 | direct / page 的 `from: header` 必填，HTTP 响应头名 |
| `key` | 无 | JSON / YAML 的版本字段、XML 的版本路径或路径数组、page 的页面版本字段，以及 direct / page 的 `from: json` / `yaml` 版本字段；不能与 `kind` / `between` 同写 |
| `xpath` | 无 | 仅 XML，与 `key` 二选一，读取完整版本的 XPath |
| `kind` | 无 | 版本文本识别器 `semver` / `date` / `digits`；适用的来源与组合见「版本标识器」与各来源章节 |
| `between` | 无 | 从原始文本截取版本的标记数组；适用的来源与组合见「版本标识器」 |
| `filter` | 不过滤 | listing 候选、JSON / YAML 来源的父发布，或独立 JSON / YAML 版本地址返回的版本值。按接口字段过滤时必须有 `key` |
| `sort` | listing 为 `semver`；JSON / YAML 不排序 | listing 接受 `semver` / `text`；JSON / YAML 接受 `semver` 且必须有 `key`。不适用于 XML |
| `rewrite` | 不改写 | 归一化来源版本，单条规则或顺序规则数组，见「版本改写」 |
| `package` | 无 | 主包内部版本派生规格，必须搭配 `from: package`，见「包内版本派生」 |

固定版本与动态版本是互斥的配置方式。page / json / yaml / magnet 未配置任何版本读取规则时允许未知版本；写了规则却无法取得版本时明确报错。

## 下载来源

`source.kind` 必填，大小写不敏感。各来源可用的主包和配套文件字段见[文件级属性](#文件级属性)。`source.files[]` 第一项是主包，后续项是配套文件；`files` 必须是数组，不能为 JSON `null` 或单个对象；每项可写对象，或写字符串作为 `url` 简写。也可省略 `files`，直接写 `source.url` 表示唯一主包；`files` 与 `source.url` 不能同时声明，即使 `files` 为空也报错。page 源不能靠 `source.url` 提供主包地址，因为它只接受页面提取；json / yaml 主包必须写 `urlKey`，xml 主包必须写 `urlKey` 或 `urlXPath`，这些来源的主包都不能用字符串简写或 `source.url` 替代。`skipExistsCheck` 默认 `false`，对 direct / github / listing / page / json / yaml / xml 有效；magnet 不做 HTTP 地址探测，也不接受 `skipExistsCheck`。

| kind | 用途 | `version.from` 可用值 |
|---|---|---|
| `direct` | 固定地址或带 `{version}` 的地址模板 | `page`（官网页面实时取）、`package`（下载后读文件信息）、`header`、`json`、`yaml`；固定版本填写 `version.value`，不得与动态取版规则混用 |
| `github` | GitHub Releases（走网页通道，不用 API） | `tag`（默认，发布 tag）、`file`（下载文件名）、`package`、`releaseTitle`（发布标题）、`releaseBody`（发布正文） |
| `listing` | 版本 / 目录列表页 | 禁止声明 `version.from`；版本由列表页候选 + `version.kind` 决定 |
| `page` | 下载详情页，按元素定位下载按钮 | `url`（默认，从下载地址识别）、`page`（从页面内容识别）、`package`、`header`、`json`、`yaml` |
| `json` / `yaml` | 接口以 JSON 或 YAML 提供下载信息 | 禁止声明 `version.from`；用 `version.key`，或 `version.kind` / `version.between` 从下载地址识别 |
| `xml` | 从 XML 文档按字段路径和条件读取版本、下载地址与摘要 | 禁止声明 `version.from`；用 `itemsKey` / `match` 筛选父记录，再按 `version.key` 读取版本；特殊结构可用 XPath |
| `magnet` | 磁力链接（BitTorrent），由 FluxDown 服务或独立 CLI 取包 | 禁止声明 `version.from`，用 `version.kind` / `version.between` 从文件名 `dn` 识别 |

`version.from` 写错取值会直接报错并列出可用值，不会静默回落。

**GitHub 走网页通道**。winst 通过 `releases/latest` 跳转和 `releases` 列表页查找发布，按需读取 `releases/expanded_assets/<tag>` 资产列表，标准下载路径为 `releases/download/<tag>/<文件>`。此流程不需要 GitHub API 令牌。

### direct 源

```json
{
  "source": {
    "kind": "direct",
    "files": [{"url": "https://example.com/app-{version}.zip"}],
    "version": {"from": "page", "kind": "semver", "between": ["Version ", " "], "url": "https://example.com/download"}
  }
}
```

- `version.value` 指定固定版本；动态规则使用 `version.from`：`page` 从页面取版本，`package` 等取包，`header` / `json` / `yaml` 从独立版本地址取值。两类写法互斥；既无固定版本又无动态取版规则时明确报错。
- `version.from` 只接受 `page` / `package` / `header` / `json` / `yaml`；写别的值会报错。`page` 必须配 `version.url` 以及 `version.kind` / `version.between` 至少一项，无法识别即报错；`fetchWith` 可选 `iwr`（默认）/ `browser`。
- `source.version.package` 只能配合 `version.from: "package"`，写法见「包内版本派生」。
- 每个文件都必须写完整地址 `url`；只写文件名通配 `file` 无法定位。地址中的 `{version}` / `{versionMajor}` / `{versionMinor}` 无法展开为版本时即报错。
- 刷新时默认探测主包地址一次。探测确认缺失时条目解析失败，响应状态和例外见[源刷新与解析锁](#源刷新与解析锁)。

### github 源

```json
{
  "source": {
    "kind": "github",
    "repo": "ip7z/7zip",
    "files": [{"file": "7z*-x64.exe"}]
  }
}
```

`source.repo` 必填，格式为 `用户名/仓库`。至少声明一个文件。只有一个 `url` 时可简写为 `source.url`。每个文件选择以下一种定位方式。

- `url` 可写完整地址，也可只写文件名（如 `"rufus-{version}.exe"`）→ 自动补全 `releases/download/<tag>/<文件名>`；逐个探测地址可用性
- `file` 使用[通用匹配规则](#通用匹配规则) → 读该发布的资产列表再匹配；无命中即报错，多命中取第一个并提示

未填 `releaseTag` 时，优先使用 `releases/latest`。读不到 `releases/latest` 时，选发布列表里版本最高的正式版。如果全是预发布版，就选第一项。按前缀筛选、读取发布信息或查找早期发布时，只查看最近两页发布记录。

**最新发布里没有所需文件时退回更早的发布。** GitHub 上常见「release 已建好、资产还在分批上传」：这时 `releases/latest` 指向的发布里还没有安装包，但上一次发布的文件是可用的。判定为「这个发布里没有要的文件」后，逐个试更早的发布，用第一个确实含有该文件的发布（最多查最近 5 个），并在结果的 `notes` 里写明「最新发布 x 里还没有这个文件，已改用更早的发布 y」。

候选与排序规则（都用网页通道，不消耗 API 配额）：

- 候选来自 `releases` 列表页，包含 tag、标题、正文和 `Pre-release` 标记。
- 缺少文件时，按版本号从高到低尝试候选。相同数字版本的正式版高于预发布，预发布数字段按数值比较（`beta.10` 高于 `beta.2`），`+build` 不参与优先级。
- 只保留版本**严格低于**所选发布且能够比较版本的候选，不自动尝试更高版本或无法确定先后的发布。
- 未声明 `releaseTag` 且所选发布为正式版时，只回退正式发布；声明前缀或所选发布本身为预发布时，允许该范围内的预发布候选。

触发条件只有两种，都属于「这个发布里没有该文件」而非配置错误：

- `file` 匹配规则在该发布的资产列表里一个都没命中，或该发布还没上传任何资产
- `files[].url` **只写了文件名**（地址由 winst 拼成）且探测确认文件缺失（`404` / `410`）

清单自己写了完整地址模板时（如 `https://…/download/v{version}/x.exe`）且探测确认文件缺失时，按配置错误报错。`latestOnly` 默认为 `false`，设为 `true` 可关闭缺文件时回退到更早发布的逻辑。`skipExistsCheck: true` 只跳过 `url` 探测，仍会按 `file` 匹配资产列表。

`version.from` 的取值与约束：

| 取值 | 版本来自 | 约束 |
|---|---|---|
| `tag`（默认） | 发布 tag | 不能同时写 `version.kind` / `version.between`（那两个是从文件名识别版本的写法） |
| `file` | 下载文件名 | 必须写 `version.kind` 或 `version.between` 之一，否则报错 |
| `package` | 主包下载后读文件信息 | 不能写 `version.kind` / `version.between` |
| `releaseTitle` | 发布标题 | 必须写 `version.between` |
| `releaseBody` | 发布正文 | 必须写 `version.between` |

`releaseTag` 是 **tag 前缀**，匹配时不区分大小写。只在该前缀的发布中按版本号取最高，包含预发布。生成版本号时会去掉前缀（`cli-v1.2.3` + 前缀 `cli-v` → 版本 `1.2.3`）。

使用 `file` 或 `package` 取版时，匹配资产和展开文件模板先用 tag 推导的版本，软件版本随后从主包文件名或包内读取。`releaseTitle` 和 `releaseBody` 则直接用识别出的版本展开模板。`{tag}` 始终取原始标签。

### listing 源

```json
{
  "source": {
    "kind": "listing",
    "indexUrl": "https://dlcdn.apache.org/maven/maven-*",
    "skipExistsCheck": false,
    "files": [
      {
        "url": "https://dlcdn.apache.org/maven/maven-{versionMajor}/{version}/binaries/apache-maven-{version}-bin.zip",
        "checksum": {
          "file": "https://dlcdn.apache.org/maven/maven-{versionMajor}/{version}/binaries/apache-maven-{version}-bin.zip.sha512",
          "format": "sha512"
        }
      }
    ],
    "version": {"kind": "semver", "filter": "preset:stable", "sort": "semver"}
  }
}
```

| source 字段 | 默认 | 约束 |
|---|---|---|
| `indexUrl` | 无 | 必填，可写字符串或字符串数组；多个列表页的版本候选合并后统一过滤与排序，目录通配规则见下文 |
| `version.kind` | 无 | 必填，只接受 `semver` / `date` / `digits` |
| `version.filter` | 不过滤 | 按[通用匹配规则](#通用匹配规则)过滤候选版本；`preset:stable` 接受 2～4 段纯数字版本及可选的单个 `v` / `V` 前缀、首尾空白 |
| `version.sort` | `semver` | `text` 按序号字符串从高到低排序，`semver` 按版本比较规则从高到低排序；其它取值报错 |
| `skipExistsCheck` | `false` | `true` 时不探测候选主包地址，直接采用排序后的首个候选 |
| `files` 或 `url` | 无 | 至少声明一个文件，只接受 `url` 定位。主包可用版本模板，固定滚动地址要求过滤后只有一个版本候选 |

`indexUrl` 没有 `*` 时按目录地址读取，路径统一以一个 `/` 结尾，查询串和片段保留。例如 `https://example.com/releases` 会读取 `https://example.com/releases/`。有 `*` 时必须为绝对 HTTP(S) 地址，只允许最后一个路径段包含 `*`，末尾 `/` 可省略；主机名、父目录中含 `*`，或同时带查询串、片段的通配地址会报错。例如 `https://dlcdn.apache.org/maven/maven-*` 会先读取 `https://dlcdn.apache.org/maven/`，再匹配该层的 `maven-*` 子目录，不递归展开下一层通配。

目录发现接受相对或绝对链接，只保留同协议、主机与端口的直接子目录，链接必须以 `/` 结尾且没有查询串或片段；上级目录、跨站链接、深层路径和普通文件均跳过。匹配出的具体目录按完整 URL 区分大小写去重并保留首次出现顺序。没有匹配目录或父目录请求失败时，该索引地址记为失败；其它列表页仍有候选时会提示部分失败并继续，没有候选时解析失败并指出地址与原因。

`semver` 优先从列表页的直接子目录链接读取完整版本目录名，去掉单个 `v` / `V` 前缀，保留预发布和构建后缀，例如 `4.0.0-rc-7`；再执行 `version.filter`。已取得目录候选但过滤后为空时直接报错，不再次从整页文本提取数字。没有版本目录候选时按版本识别器扫描整页文本；这类数字扫描不保留预发布后缀，因此 `preset:stable` 只对完整版本目录候选提供严格的正式版筛选。`date` / `digits` 均按原识别器扫描整页文本。

候选经过滤与排序后，**从高到低逐个探测主包地址可用性**（上限 8 个候选），探测确认缺失（`404` / `410`）时继续试下一项。首个可用或无法确认的候选即被采用，无法确认时会记录提示。Maven 示例通过完整目录候选和 `preset:stable` 排除预发布，再用 `{versionMajor}` 同时展开安装包与 SHA512 地址，使正式版本不受固定主版本目录限制。

主包 URL 不含版本占位符时，列表必须专用于该滚动文件，且过滤后只有一个版本候选；多个候选会报无法确认文件对应版本，`skipExistsCheck` 不跳过此检查。目录同时列出多个文件日期时，应改用 `page`，从目标文件所在行截取日期，不能把全页最大日期当作它的版本。例如 Debian weekly ISO 可用 `link.text: "debian-testing-amd64-DVD-1.iso"`、`version.from: "page"`、`version.kind: "date"`、`version.between: ["debian-testing-amd64-DVD-1.iso</a>", "</tr>"]` 关联链接与同一行的日期。

### page 源

```json
{
  "source": {
    "kind": "page",
    "pageUrl": "https://www.microsoft.com/en-us/download/details.aspx?id=49117",
    "link": {"class": "dlcdetail__download-btn"},
    "files": [{"file": "*.exe"}],
    "fetchWith": "browser",
    "version": {"from": "url", "kind": "semver"}
  }
}
```

浏览器抓取与点击取址各自使用一次整体截止时间，覆盖启动、协议命令、页面等待、点击、读取和代理尝试；耗尽后停止后续点击并清理会话。导航错误、禁止下载设置失败、无法取得退出码或非零退出均不采纳页面内容。临时目录只有在重新查询确认对应浏览器进程已退出后才删除，清理失败时保留目录。页面来源解析成功时，清理失败的原因记入解析备注。解析也失败时，清理原因附在解析错误之后。

自动使用无头浏览器取址时，winst 为各文件分别取得下载请求所需的 Cookie、Referer 和 User-Agent，然后关闭浏览器。页面凭据仅保留在当前 winst 进程内。下载中断后，当前文件的实际地址带查询参数时会重新解析页面，仅下载页地址带查询参数时沿用当前文件地址。手动粘贴直链的主包不使用这些凭据。

取址方式 `link` 与 `click` **二选一**（同时写会报错）：

| 字段 | 用途 | 约束 |
|---|---|---|
| `fetchWith` | 选择页面抓取方式 | `iwr`（默认，发送 HTTP 请求）或 `browser`（使用无头 Edge）。直接使用 `click` 时默认且只能用 `browser` |
| `link` | 在页面 HTML 里定位 `<a>`，相对链接以页面的最终地址为基准 | `class` / `id` / `text` / `href` 至少写一个非空条件 |
| `click` | 点击页面控件获取下载地址 | 写成步骤数组，每一步至少指定一个条件 |
| `thenLink` | `link` 命中的是网页（中转页）时，再抓一层定位真实地址 | 必须搭配 `link`；不能与 `thenClick` 同用；需要 `thenLink.link`（中转页上的定位规则，至少写一个条件）或 `files[0].file`；显式写了空的 `thenLink.link` 时即使有 `files[0].file` 也会被拒绝 |
| `thenClick` | `link` 命中中转页后还要在浏览器里点按钮取址 | 必须搭配 `link`；不能与 `click` 同用；步骤数组每一步至少要一个条件 |
| `thenPasteUrl` | `link` 命中中转页，下载时由用户粘贴主包直链 | 仅限 `page` 来源，必须是 JSON 布尔值，默认 `false`。设为 `true` 时必须搭配有效的 `link`，与 `click`、`thenClick`、`thenLink`、主包 `checksum.click` 和兼容字段 `hashClick` 互斥 |
| `files[0].checksum.click` | 取址成功后，在同一无头浏览器会话中点击控件并读取可见摘要 | 必须搭配 `click` 或 `thenClick`，且主包 `checksum.format` 必须是 `page`。步骤写法与 `click` 相同。未声明时不做额外点击 |

`link` / `thenLink.link` / `click` / `thenClick` / `files[0].checksum.click` 的条件键只有 `class`、`id`、`text`、`href`。`class` / `id` / `text` 都是不区分大小写的子串匹配，`href` 使用[通用匹配规则](#通用匹配规则)；同一步写多个条件时必须全部满足。`source.link` 与 `thenLink.link` 的空对象 `{}`、所有条件都为空字符串，都会报 `source.link 至少要写一个条件` 或 `source.thenLink.link 至少要写一个条件`；`click` / `thenClick` / `files[0].checksum.click` 的任一步为空也同样报错。`click` 与 `thenClick` 实际执行都使用无头浏览器；使用 `thenClick` 时，`fetchWith` 决定怎样打开第一个下载页。后面的中转页总是用 Edge 打开。`files[0].checksum.click` 在取址成功拿到下载地址**之后**执行，不参与下载事件捕获——下载步骤仍写在 `click` / `thenClick` 里。

`link` 在下载页无命中时会检查 iframe。声明 `files[0].file` 后，winst 先按该规则筛选第一层链接，取第一个命中项。自动取址时，完整 URL 和文件名只要有一个匹配即可。若第一层链接指向中转页，需确保规则也能匹配中转页地址。

- `thenLink` 声明了 `thenLink.link` 时只按它筛选中转页上的链接，否则使用 `files[0].file`。
- `thenClick` 和直接使用 `click` 都会用已声明的 `files[0].file` 筛选浏览器捕获的下载地址。
- `thenPasteUrl` 只按中转页地址中识别出的源文件名筛选，详见[下载时手动粘贴直链](#下载时手动粘贴直链)。

`version.from: "header"` / `"json"` / `"yaml"` 优先使用独立版本地址（见「独立版本地址」）；其中 `json` / `yaml` 的 `version.key` 指接口字段，不读取页面字段。其余取值与优先级：

1. `version.key`（页面数据里的字段名）直接读完整版本，不能与 `version.kind` / `version.between` 同写
2. `version.from: "page"` → 在页面 HTML 里按 `version.kind` / `version.between` 识别
3. `version.from: "url"`（默认）→ 在命中的下载地址里识别
4. 完全未声明版本字段与识别规则时可保留未知版本；声明的字段或规则取版失败时报错，不允许用条目固定版本兜底
5. `version.from: "package"` → 页面 / 地址都不找版本，等主包下载后取；此时不能再写 `version.key` / `version.kind` / `version.between`

`source.pageUrl` 必填。只下载主包且无需指定文件属性时，可省略 `files`。主包地址由页面提取，`files[0]` 不能写 `url`，可写 `file`、`name`、`checksum` 等属性。主包 `dest` 忽略并提示。第 2 项起为附件，须写完整的 `url`，可带 `{version}`。省略 `dest` 且不解压的附件只保存在缓存中。`skipExistsCheck` 默认 `false`，控制自动取址后的主包地址探测。

主包使用 `files[0].checksum.format: "page"` 时，默认按文件名在页面条目内就近提取摘要，条目边界与 `digest` 相同。若摘要只在点击后的文案或弹层里出现，可搭配 `click` 或 `thenClick` 声明 `source.files[0].checksum.click`，步骤写法与 `click` 相同。取址成功后，浏览器在同一无头会话中执行 `checksum.click`，从可见文本中读取唯一的 32 / 40 / 64 / 128 位十六进制摘要。摘要尚未出现或暂时不唯一时会限时重试。版本和就近摘要取自额外点击前的页面快照。校验优先采用就近提取的摘要，提取失败时采用点击取得的摘要。两种方式都未取得可用摘要时，报无法提取校验值。

#### 下载时手动粘贴直链

站点要求用户在中转页完成验证才能复制下载链接时，可设置 `source.thenPasteUrl: true`。例如，以下条目用列表页上的文件名选择语言和架构，再从该文件所在条目读取摘要。

```json
{
  "id": "Win11",
  "name": "Windows 11 商业版",
  "type": "download",
  "source": {
    "kind": "page",
    "pageUrl": "https://ntriver.org/download-windows-11",
    "link": {"href": "https://ntriver.org/drive?zh-cn_windows_11_business*_x64_*.iso"},
    "thenPasteUrl": true,
    "version": {"between": ["version_", "_x64"]},
    "files": [{"file": "*.iso", "checksum": {"format": "page"}}]
  }
}
```

- `fetchWith` 只控制列表页，默认使用 HTTP 请求。刷新清单不会打开中转页。需要用户提供主包直链时，winst 在默认浏览器中打开中转页，用户将直链粘贴到原终端。附件仍按各自的声明下载。使用 `--yes`、静默取包或重定向输入时无法提示粘贴，建议先在终端执行 `winst download <id>`。详见[在终端粘贴下载直链](cli.md#在终端粘贴下载直链)。
- 对每条候选链接，winst 从 URL 路径末尾提取文件名。查询串不含 `&`、`=` 或 `;` 时，也会将它解码一次作为候选名称，如 `/drive?example.iso`。名称必须是安全的单层文件名，并符合已声明的 `files[0].file`。有查询串且未写文件规则时，只考虑带扩展名的名称。跳过无法唯一确定名称的链接，按原顺序选第一个有效链接，全部跳过时才报错。
- `files[0].name` 只决定本地保存名。检查直链响应中的文件名、在列表页或外部校验文件中按名称查找摘要时，均使用源文件名。响应未提供明确文件名时仍可继续，建议声明摘要以校验内容。
- `version.from: "url"` 使用选中的中转页地址。`checksum.format: "page"` 按源文件名在列表页就近提取摘要，同一条目列出多种算法时优先采用 SHA-256。也可使用固定的 `checksum.value` 或独立的绝对 HTTP(S) `checksum.file`。解析时还没有主包直链，因此主包不能使用 `checksum.header`、相对的 `checksum.file` 或 `{urlQuery:参数名}`。这些约束同样适用于兼容字段 `hashHeader` 和 `hashFile`。
- 无论 `skipExistsCheck` 如何设置，winst 都不会把中转页当作文件探测。建议提供版本或摘要。缓存需要依靠远端大小、ETag 或修改时间判断是否可用时，中转页不能提供这些信息，需重新取包。

#### 点击取址和读取摘要

飞牛 fnOS 示例（下载点「直接下载」，摘要在「MD5」控件弹出的文案里）：

```json
{
  "source": {
    "kind": "page",
    "pageUrl": "https://fnnas.com/download",
    "fetchWith": "browser",
    "click": [{"text": "飞牛 fnOS"}, {"text": "X86"}, {"text": "直接下载"}],
    "files": [{"file": "fnos_*.iso", "checksum": {"format": "page", "click": [{"text": "MD5"}]}}],
    "version": {"kind": "semver"}
  }
}
```

### JSON 与 YAML 源

`source.kind` 按接口响应格式填写 `json` 或 `yaml`。两种格式共用下表中的字段和匹配规则。接口可以直接返回文件信息，也可以先返回目录索引，再读取选定的详情接口。索引和详情都按 `source.kind` 解析。`follow` 最多增加一次 GET。省略时直接从 `apiUrl` 的响应解析发布与文件。

YAML 接口每次返回一份文档。根节点可以是块映射、由映射组成的块序列，或单行无引号文本。映射可以嵌套，键区分大小写。从键的首字符到分隔冒号前最多允许 1024 个 Unicode 字符。同一映射内的键必须唯一，不同映射可以分别声明 `sha512`。序列保留顺序，只有一项时也能用下标 `0` 访问。以下响应可通过 `version` 读取版本，通过 `files.0.url` 读取带片段的完整地址。

```yaml
version: 2.10
files:
  - url: https://example.com/app.exe#x64  # Windows 下载地址
    size: 12345
```

- 用空格缩进，同一映射的键对齐，同一序列的短横线对齐。序列项的第一个键可以写在短横线后，也可以另起一行缩进。作为映射值的序列，其短横线可与所属键对齐。
- 在无引号文本中，冒号后跟空格、制表符或行尾才分隔键值。井号出现在行首或空白之后才开始注释。解析器忽略空行和注释，所有标量按文本读取，保留版本号的尾零、URL 片段和 Base64 末尾的 `=`。
- 重复键或错误缩进会报告语法错误。引号标量、流式集合、多行标量、标签、锚点、别名、显式键、空节点、非映射序列项、指令和文档标记（`---`、`...`）均超出支持范围。空文档和多文档流也会报错。遇错停止解析，错误信息包含接口地址、YAML 行号和原因。此语法同样适用于 `follow` 详情接口和独立 YAML 版本地址。

| source 字段 | 默认 | 约束 |
|---|---|---|
| `apiUrl` | 无 | 必填，初始接口的固定地址；不支持 `{version}` / `{versionMajor}` / `{versionMinor}` / `{tag}` 占位符，写入会报错 |
| `follow` | 不跟随 | 可选对象，先从初始响应选择唯一索引项并读取下一接口；只接受下表列出的字段，所有字段值必须为字符串，不接受数组、JSON `null` 或嵌套 `follow` |
| `itemsKey` | 整个响应 | 发布对象或发布数组所在字段；相对于跟随后接口的响应，未声明 `follow` 时相对于初始响应；单对象作为一个候选 |
| `version.key` | 空 | 字符串，字段路径相对于父发布对象。路径须指向单个版本标量，指向映射或序列会报错。例如响应为嵌套映射时可写 `version.number`。非空的 `version.filter` / `version.sort` 均要求它非空。未配置时按 `version.between` / `version.kind` 从最终主包 URL 识别版本 |
| `version.filter` | 不过滤 | 字符串，非空时对 `version.key` 取出的原始完整字符串应用[通用匹配规则](#通用匹配规则)，匹配前不去空白、不提取或规范化版本；必须配合非空 `version.key` |
| `version.sort` | 保留接口顺序 | 字符串，非空时只接受 `semver`，按版本比较规则选择最高版本的父发布，最高版本并列时报歧义；必须配合非空 `version.key`。排序接受去掉首尾空白后的完整单行版本形状，不执行严格 SemVer 格式校验 |
| `version.between` | 空 | 未声明 `version.key` 时，从最终主包 URL 按标记截取版本；与 `version.kind` 同写时先截取，再按识别器提取 |
| `version.kind` | 空 | 未声明 `version.key` 时，从最终主包 URL 或 `version.between` 截取后的文本按识别器取版本，取值见「版本标识器」 |
| `skipExistsCheck` | `false` | 是否跳过最终主包 URL 的存在性探测，不影响接口 GET |

`follow` 只从初始响应选择索引项，不使用主包的 `files[].match` / `file` 条件：

| follow 字段 | 默认 | 约束 |
|---|---|---|
| `itemsKey` | 整个初始响应 | 索引对象或索引数组所在字段；单对象作为一个候选 |
| `versionKey` | 空 | 索引项的版本字段；非空的 `versionFilter` / `sort` 及 `apiUrl` 中的版本占位符均要求它非空。用于索引选择与跟随地址模板，不作为软件最终版本 |
| `versionFilter` | 不过滤 | 非空时按通用匹配规则过滤索引版本的原始完整字符串，匹配前不去空白或规范化；必须配合非空 `versionKey` |
| `sort` | 不排序 | 非空时只接受 `semver`，选择最高版本的索引项，版本校验与 `source.version.sort` 相同；未配置时过滤后的候选必须恰好一个；最高版本并列同样报歧义 |
| `apiUrl` | 无 | 与 `urlKey` 必须二选一；完整详情接口地址，可使用 `{version}` / `{versionMajor}` / `{versionMinor}`，不接受 `{tag}` 或其它占位符。使用版本占位符时必须配合非空 `versionKey` |
| `urlKey` | 无 | 与 `apiUrl` 必须二选一；相对于选中的索引项读取完整详情接口地址，不对该字段值展开占位符 |

`follow.apiUrl` 和 `follow.urlKey` 取得的地址都允许跨域，必须为绝对 `http://` 或 `https://` URL；相对地址、本地路径、UNC 路径、其它协议和非法 URL 均报错。两字段必须只声明一个，同时声明即使其中一个为空也报错；声明值必须为非空字符串，不能写数字、数组、对象或 JSON `null`。

`follow.apiUrl` 中的 `{version}` 取首响应选中索引项的 `follow.versionKey`，先去首尾空白及单个 `v` / `V` 前缀；`{versionMajor}` / `{versionMinor}` 分别取该规范化版本按 `.` 切分的第一段 / 第二段；使用 `{versionMinor}` 时版本必须至少有两段，否则报错。字段缺失、值为空或无法作为完整版本使用时明确报错。跟随地址的版本与第二响应的 `source.version.key` 相互独立：前者决定请求哪个详情接口，后者决定最终软件版本。



所有字段路径支持点分嵌套与数字数组下标，例如 `products.0.url`。键名自身含点时用单引号包住该段：对象的单个键 `releases.json` 应写为 `"'releases.json'"`，嵌套文件名可写为 `files.'x.zip'.url`。本写法不支持数组条件表达式或通配查询。

`version.key`、`version.filter`、`version.sort` 和主包 `itemsKey` 配置值的首尾空白会去掉，空字符串按未配置处理；`checksum.fileMatch` 声明时须为非空字符串；声明时必须为字符串，不能写数字、数组、对象或 JSON `null`。`follow` 的所有字段也必须为字符串，其中所选地址字段 `apiUrl` 或 `urlKey` 不能为空。

主包 `files[0]` 的选择与版本归属：

- `urlKey` 必填；只写 `file` 无法定位地址，`url` 与 `urlKey` 互斥。`urlKey` 可配 `file`，对完整下载 URL 和提取的文件名应用同一条规则，任一匹配即可。
- `files[0].itemsKey` 未配置时，父发布本身也是文件项。非空时从每个父发布的该字段取子文件数组或单个子文件；`match`、`file`、`urlKey`、`checksum.key`、`checksum.fileKey` 均相对于子文件，而 `source.version.key` 始终相对于父发布。
- 未声明 `version.sort`、`version.filter`、主包 `itemsKey` 时，按接口顺序采用第一个满足 `match` / `file` 且能读到 URL 的父项；只声明 `version.filter` 时先过滤父项，再按相同方式选文件。
- 声明 `version.sort: "semver"` 时先选唯一最高父发布，再选文件；该发布缺少目标文件、字段或有效下载地址即报错，不尝试较低版本。
- 配置非空主包 `itemsKey` 时必须先确定唯一父发布，再要求 `match` / `file` 恰好匹配一个子文件；没有排序且父发布不唯一，或子文件多匹配，均报歧义。
- `match` 是字段路径到期望文本的对象。各字段值与期望文本都去掉首尾空白后做完整比较，忽略大小写。所有条件都要满足。`match` 不支持通配或正则，`file` 使用[通用匹配规则](#通用匹配规则)。
- 版本优先取父发布的 `version.key`；未写它时，从最终主包 URL 先按 `version.between` 截取，再按 `version.kind` 识别，完全未声明版本规则时可保留未知版本；声明规则但识别失败时报错，不能用固定版本兜底。
- `checksum.key` / `checksum.fileKey` 只在主包读取；`checksum.key` 定位文件摘要，可用 `checksum.encoding` 指定编码。`checksum.fileKey` 定位校验文件的地址，可用 `checksum.format` 指定文件格式。第 2 项起的配套文件必须填写完整地址 `url`，不能使用 `urlKey` 或 `itemsKey`。
- `checksum.fileMatch` 只支持 `json` / `yaml` 主包，非空时必须配合非空 `files[0].itemsKey`，并与非空 `checksum.file` / `checksum.fileKey` 互斥。它在选中父发布的同一子文件集合中，用主包的 `urlKey` 读取每个子文件的地址，再按完整地址或文件名应用通用匹配规则；必须恰好匹配一个校验文件，缺少匹配或匹配多个都报错；匹配出的地址必须为绝对 HTTP(S) 地址，否则报错。主包的 `match` / `file` 条件不参与校验文件筛选。
- `checksum.fileMatch` 取得的校验文件地址可配 `checksum.format`，默认 `sha256sums`；新 `checksum` 对象只选一种摘要来源，不能同时填写 `key` 与 `fileMatch`。接口只提供校验文件链接时，取得摘要需要额外 GET 校验文件。

启用版本过滤或排序时，缺少版本字段、版本为 `null` 或空字符串的候选会被排除，排除后没有候选才报错；其余候选参与原文过滤与版本比较。没有启用过滤或排序但配置了非空 `source.version.key` 时，选中的发布缺少该字段或字段为空仍会报错。请求失败、响应不符合指定格式、集合字段缺失、排序版本不是完整单行版本形状、跟随地址非法或候选歧义，也会使条目解析失败并指出步骤或字段。详情响应只用来读取发布及其文件。请求使用现有 HTTP 代理和进程内缓存。

下面的 `source` 从 Antigravity App 的官方 Windows x64 YAML 更新接口读取版本号。在 `files` 中按文件名选择安装器，然后从同一条文件记录读取下载地址和 Base64 编码的 SHA-512。ARM64 条目使用 `latest-arm64-win.yml` 和 `Antigravity-arm64.exe`。

```json
{
  "kind": "yaml",
  "apiUrl": "https://antigravity-hub-auto-updater-974169037036.us-central1.run.app/manifest/latest-x64-win.yml",
  "version": {"key": "version"},
  "files": [{
    "itemsKey": "files",
    "file": "Antigravity-x64.exe",
    "urlKey": "url",
    "checksum": {"key": "sha512", "encoding": "base64"}
  }]
}
```

下面的完整 `source` 从微软发布索引选择最高正式版本，用其主版本展开详情接口地址，再按第二响应中的 `windowsdesktop.version` 选择最高正式发布的 Windows Desktop Runtime x64 安装器及官方摘要。索引与发布分别过滤，不使用固定数组下标；`preset:stable` 会排除 `preview` / `rc` 版本。

```json
{
  "kind": "json",
  "apiUrl": "https://builds.dotnet.microsoft.com/dotnet/release-metadata/releases-index.json",
  "follow": {
    "itemsKey": "releases-index",
    "versionKey": "latest-release",
    "versionFilter": "preset:stable",
    "sort": "semver",
    "apiUrl": "https://builds.dotnet.microsoft.com/dotnet/release-metadata/{versionMajor}.0/releases.json"
  },
  "itemsKey": "releases",
  "files": [
    {
      "itemsKey": "windowsdesktop.files",
      "match": {"rid": "win-x64"},
      "file": "windowsdesktop-runtime-*-win-x64.exe",
      "urlKey": "url",
      "checksum": {"key": "hash"}
    }
  ],
  "version": {"key": "windowsdesktop.version", "filter": "preset:stable", "sort": "semver"}
}
```

Graphviz 的 GitLab 最新发布接口同时提供版本和资产链接。主包与校验文件在同一 `assets.links` 集合中分别筛选，只选择 Windows Release 版 ZIP，排除 Debug 和 MSYS2 包；摘要从匹配的 `.sha256` 文件取得。

```json
{
  "kind": "json",
  "apiUrl": "https://gitlab.com/api/v4/projects/graphviz%2Fgraphviz/releases/permalink/latest",
  "files": [
    {
      "itemsKey": "assets.links",
      "urlKey": "url",
      "file": "windows_*_cmake_Release_Graphviz-*-win64.zip",
      "checksum": {"fileMatch": "windows_*_cmake_Release_Graphviz-*-win64.zip.sha256"}
    }
  ],
  "version": {"key": "tag_name"}
}
```

### xml 源

XML 源使用普通字段路径定位元素和属性，再用 `match` 筛选记录。下面的 `source` 先选 `platform-tools` 的正式频道包，再从包内选 Windows 归档；版本从父包读取，下载地址和摘要从归档读取：

```json
{
  "kind": "xml",
  "apiUrl": "https://dl.google.com/android/repository/repository2-1.xml",
  "itemsKey": "remotePackage",
  "match": {"@path": "platform-tools", "channelRef.@ref": "channel-0"},
  "baseUrl": "https://dl.google.com/android/repository/",
  "files": [
    {
      "itemsKey": "archives.archive",
      "match": {"host-os": "windows"},
      "urlKey": "complete.url",
      "checksum": {"key": "complete.checksum"}
    }
  ],
  "version": {"key": ["revision.major", "revision.minor", "revision.micro"]}
}
```

`@path` 表示 `path` 属性，`channelRef.@ref` 表示 `channelRef` 子元素的 `ref` 属性。`version.key` 数组按填写顺序读取各段，再用 `.` 连接；也可写单个字段路径，直接读取完整版本。每段都必须存在且唯一，缺段不会补零。

| source 字段 | 默认 | 约束 |
|---|---|---|
| `apiUrl` | 无 | 必填字符串，读取 XML 文档的固定绝对 HTTP(S) 地址；不支持 `{version}` / `{versionMajor}` / `{versionMinor}` / `{tag}` 占位符 |
| `itemsKey` | 无 | 与 `itemsXPath` 必须二选一；从 XML 根元素出发，按普通字段路径读取父记录候选，再按 `match` 筛选；结果必须唯一 |
| `match` | 不过滤 | 对象，键为候选父记录中的普通字段路径，值为期望字符串；只配合 `itemsKey` 使用，所有条件都必须满足 |
| `version.key` | 无 | 与 `version.xpath` 必须二选一；相对于选中的父记录，写非空字段路径字符串，或非空字符串数组；数组中每个路径必须读取到唯一非空文本，再用 `.` 连接 |
| `itemsXPath` | 无 | 高级写法，相对于 XML 文档选择唯一父记录；与非空 `itemsKey` 互斥，不能搭配 `source.match` |
| `version.xpath` | 无 | 高级写法，相对于父记录读取完整版本；与 `version.key` 互斥，可写节点路径或返回字符串的 XPath 表达式 |
| `baseUrl` | 空 = 未配置 | 解析相对下载地址时必填；非空时必须为末尾带 `/`、无查询串和片段的绝对 HTTP(S) 目录地址；XML 返回绝对 HTTP(S) 地址时直接采用 |
| `skipExistsCheck` | `false` | 是否跳过最终主包地址的存在性探测，不影响 XML 文档 GET |
| `files` | 无 | 至少一项；主包必须为含 `urlKey` 或 `urlXPath` 的对象；配套文件还可写字面地址或模板 `url`，支持通用文件属性 |

普通字段路径用 `.` 逐层读取子元素，不递归搜索；属性必须写成最后一段的 `@属性名`。`source.itemsKey` 从 XML 根元素起算，因此示例不需要在路径中写 `sdk-repository`；`files[].itemsKey` 从选中的父记录起算。元素和属性均按 `LocalName` 匹配，忽略命名空间前缀及默认命名空间，名称区分大小写。同名节点即使属于不同命名空间，也会一起参与匹配，最终仍须满足唯一性要求。

普通路径不接受空段、前后点、数组下标、`..`、引号段或 XPath 表达式，也不能填写命名空间前缀。路径名包含 `.` 或需要其它 XML 查询时，使用下方的 XPath 写法。

`source.match` 和 `files[].match` 都必须为对象，值必须为字符串。期望值与节点文本去首尾空白后按区分大小写的完整文本比较，不使用通配或正则规则；值只作为文本比较，不拼接进 XPath。条件字段缺失时排除该候选，字段匹配多个节点时直接报错；筛选结束后必须恰好保留一个候选，不按顺序取第一条、不挑最高版本，也不回退到其它频道或平台。

文件级取值范围与搭配：

- `files[].itemsKey` 可选，未配置时以父记录本身作为文件记录；配置后按该路径读取文件候选，再按本项 `match` 筛选唯一文件记录。它适用于主包和配套文件。
- `source.version.key` / `version.xpath` 始终相对于父记录；`files[].urlKey` / `urlXPath` / `checksum.key` / `checksum.xpath` 相对于本项选中的文件记录。示例中的 `revision` 属于父包，`complete` 属于 Windows 归档。
- 主包的 `urlKey` 与 `urlXPath` 必须二选一，配套文件也可用字面 `url`；`url`、`urlKey`、`urlXPath`、`file` 的定位方式互斥。XML 的 `urlKey` 不能配 `file`；JSON / YAML 主包的 `urlKey` + `file` 组合不受此限制。
- `checksum.key` 与 `checksum.xpath` 可选，不能同时声明。配置后必须读取到唯一非空的十六进制摘要，长度只接受 32 / 40 / 64 / 128，分别按 MD5 / SHA1 / SHA256 / SHA512 校验。不读取 XML 中的算法属性，也不需要 `checksum.format`。`checksum` 对象只选一种摘要来源，不能与固定值、校验文件或响应头混写。Android 示例的 `checksum` 按摘要长度识别为 SHA1。
- XML 返回相对下载地址时按 `baseUrl` 拼接，缺少基址即报错；最终地址必须为绝对 HTTP(S) 地址，本地文件、UNC 路径或其它协议均不接受。配套文件的字面 `url` 也可配 `baseUrl` 写相对地址，版本占位符按本文件版本展开，还可配 `versionListUrl` 独立取版，候选下载地址在展开版本并按 `baseUrl` 补全后探测；`urlKey` / `urlXPath` 文件不能配置 `versionListUrl`。

`apiUrl`、`itemsKey`、`itemsXPath`、`version.xpath`、`baseUrl`、文件项中的 `itemsKey` / `urlKey` / `urlXPath` / `checksum.key` / `checksum.xpath` 声明时必须为字符串；`version.key` 只接受字符串或非空字符串数组，数组每项均须非空字符串。数字、对象和 JSON `null` 不能代替这些字段。配置路径与 XPath 的首尾空白会去掉；必填项为空时报错，可选的文件 `itemsKey` 和 `baseUrl` 为空时按未配置处理。`checksum.key` 和 `checksum.xpath` 用到哪一项，就给它填上对应的非空路径或 XPath。用不到的可以省略。

版本文本去首尾空白与单个 `v` / `V` 前缀后必须为有效完整版本，不接受首尾点或连续点；读取失败时报错。普通路径读取版本的每个字段都要求唯一，避免组合版本时悄悄使用重复字段中的第一项。

特殊 XML 结构可直接使用 XPath。下面的配置片段使用同一 Android 仓库：保留上例的 `kind` / `apiUrl` / `baseUrl`，移除 `source.itemsKey` / `match` / `version.key`，改用这些高级字段：

```json
{
  "itemsXPath": "//remotePackage[@path='platform-tools' and channelRef/@ref='channel-0']/archives/archive[host-os='windows']",
  "files": [{"urlXPath": "complete/url", "checksum": {"xpath": "complete/checksum"}}],
  "version": {"xpath": "concat(../../revision/major, '.', ../../revision/minor, '.', ../../revision/micro)"}
}
```

XPath 使用 .NET 的 XPath 1.0 规则，不使用通用匹配规则，也不展开版本占位符。`itemsXPath` 必须返回唯一节点；值表达式返回节点集时必须恰好包含一个节点，返回字符串时直接取值，数字和布尔结果不接受。值会去首尾空白，缺失、空值、多匹配或非法表达式均报错。字符串表达式内部的参数按 XPath 规则取值，不检查每个参数路径是否唯一。未绑定自定义命名空间前缀；需要显式处理命名空间时可用 `local-name()`，例如 `*[local-name()='complete']/*[local-name()='url']`。

普通路径与 XPath 可以按字段组合，但同一用途的两种写法不能同时配置：`itemsKey` / `itemsXPath`、`version.key` / `version.xpath`、`urlKey` / `urlXPath`、`checksum.key` / `checksum.xpath` 分别互斥。使用 `itemsXPath` 时不能再配 `source.match`；文件筛选仍可使用普通 `itemsKey` / `match`。

XML 请求使用现有 HTTP 代理与进程内缓存。XML 格式非法、文档含 DTD 或外部实体、筛选不唯一、字段缺失、版本或摘要无效、地址非法，都会明确报错。主包地址探测的 `404` / `410` 与网络结果未知处理沿用通用规则。

### magnet 源

```json
{
  "source": {
    "kind": "magnet",
    "files": ["magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=demo-1.2.3.zip"],
    "version": {"kind": "semver"}
  }
}
```

- 至少声明一个文件，单个磁力链接可直接写在 `source.url`。每个地址必须是以 `magnet:` 开头的完整磁力链接，不接受 `{version}` / `{versionMajor}` / `{versionMinor}` / `{tag}` 占位符。
- 只有声明 `version.kind` 或 `version.between` 时才从文件名（`dn` 参数）识别；两者同写时先按 `version.between` 截取，再按 `version.kind` 识别。未声明规则时可保留未知版本；声明规则但识别失败时报错，不允许声明固定版本兜底
- 文件大小从 `xl` 参数取；`files[].name` 可覆盖文件名，未写时用 `dn`
- 优先交给本机 FluxDown 服务处理。服务未接单时使用独立的 `FluxDown-CLI`。磁力链接不能使用 HTTP 引导下载。

## 版本号处理

### 独立版本地址（direct / page）

`source.version.from` 在 `direct` / `page` 中支持 `header` / `json` / `yaml`，将版本获取与下载地址解析分开。固定 `version.value` 与这些动态规则互斥。

| source 字段 | 默认 | 约束 |
|---|---|---|
| `version.url` | 无 | 必填完整版本地址。地址中不能使用 `{version}` / `{versionMajor}` / `{versionMinor}` 占位符 |
| `version.header` | 无 | `header` 必填；向 `version.url` 发 HEAD，按不区分大小写的响应头名取值 |
| `version.key` | 无 | `json` / `yaml` 必填字符串。向 `version.url` 发 GET，按 `version.from` 解析响应，按字段路径读取版本。支持点分路径和数组下标，如 `0.version` |
| `version.filter` | 不过滤 | 仅 `json` / `yaml` 读取；非空字符串时，对版本值的原始完整字符串应用[通用匹配规则](#通用匹配规则)，过滤前不去空白、不提取或规范化版本；必须配合非空 `version.key` |
| `version.sort` | 不排序 | 仅 `json` / `yaml` 读取；非空时只接受字符串 `semver`，按版本比较规则选择唯一最高版本；必须配合非空 `version.key` |

YAML 版本路径须定位到单个版本文本，如 `version` 或 `releases.0.version`。JSON 还可以定位到版本值组成的数组。候选先按 `version.filter` 过滤，再按 `version.sort` 排序，最终必须恰好剩下一个版本。多个候选没有配置排序或过滤后仍有多个时会报错，排序的最高版本对应多个候选也会报歧义。排序前要求版本去掉首尾空白后是完整单行版本形状，不执行严格 SemVer 格式校验。

`version.key`、`version.filter` 和 `version.sort` 配置必须为字符串，不能写数字、数组、对象或 JSON `null`；配置值会去首尾空白，空的 `version.filter` / `version.sort` 按未配置处理。过滤作用于接口返回的原始完整版本字符串，之后才去版本首尾空白与单个 `v` / `V` 前缀。启用过滤或排序时，数组内为 `null` 或空字符串的候选会被排除；没有可用候选时明确报错。

请求失败、版本接口响应格式无效、字段或响应头缺失、最终版本为空或无效，以及筛选没有唯一结果时，条目解析失败，不回退其它来源版本。`header` 不能声明 `version.filter` / `version.sort`。独立版本请求使用 HTTP 通道的代理和进程内缓存；page 的 `fetchWith` 仍只控制下载页面抓取。不能声明 `version.kind` / `version.between`。这几种方式直接使用头或字段的完整版本值。`source.version.package` 只允许配合 `version.from: "package"`。

下面的 `source` 从 NuGet 的版本数组中选出最高正式版，再按主次版本与完整版本展开安装器地址。`preset:stable` 排除 `preview` / `experimental`，接受 2～4 段纯数字版本及可选的单个 `v` / `V` 前缀、首尾空白；例如 `2.6.5` 展开为 `2.6/2.6.5`：

```json
{
  "kind": "direct",
  "files": [
    {
      "url": "https://aka.ms/windowsappsdk/{versionMajor}.{versionMinor}/{version}/windowsappruntimeinstall-x64.exe"
    }
  ],
  "version": {
    "from": "json",
    "url": "https://nuget.azure.cn/v3-flatcontainer/microsoft.windowsappsdk/index.json",
    "key": "versions",
    "filter": "preset:stable",
    "sort": "semver"
  }
}
```

响应头取版使用 `version.header`：

```json
{
  "kind": "direct",
  "files": [{"url": "https://persistent.oaistatic.com/codex-app-prod/ChatGPT-x64.msix"}],
  "version": {
    "from": "header",
    "url": "https://persistent.oaistatic.com/codex-app-prod/ChatGPT-x64.msix",
    "header": "x-ms-meta-package_version"
  }
}
```

### 占位符

| 占位符 | 展开为 | 可用位置 |
|---|---|---|
| `{version}` | 本次解析出的版本；`source.follow.apiUrl` 使用首响应选中项的版本 | `source.follow.apiUrl`、`files[].url` / `file` / `name` / `checksum.value` / `checksum.file` / `versionListUrl`、`postInstallCopy.from` / `to`、`postInstall` / `uninstall.commands` / `restoreOnUpdate.list` / `restoreOnUpdate.install` 的 `exe` / `args`、`installArgs` / `uninstall.args` / `installerExe`、`uninstall.name`、`mainExe`、`keep`、`env` 的值、`addToPath`、`detect.name` / `versionKind` / `pathGlob` / `jsonKey` / `versionArgs` / `exe` |
| `{versionMajor}` | 版本号按 `.` 切分的第一段（`2.57.1` → `2`） | 同上 |
| `{versionMinor}` | 版本号按 `.` 切分的第二段（`2.6.5` → `6`）；版本不足两段时报错，不补零 | 同上 |
| `{tag}` | 用标签原文匹配文件名。例如 `v1+2` 中的 `+` 匹配加号，在 `re:` 规则里也一样 | github 源的 `files[].file` |
| `{tag}` | 按网址路径段编码。例如标签 `v1+2` 在下载网址里展开为 `v1%2B2` | github 源的 `files[].url` |
| `{urlQuery:参数名}` | 本文件下载地址查询串里该参数的值 | `files[].checksum.file`，启用 `thenPasteUrl` 的主包除外 |
| `{installDir}` / `{installRoot}` | 实际路径 | `installArgs`、`env`、`addToPath`、`postInstall`、`uninstall.commands`、`restoreOnUpdate.list`、`restoreOnUpdate.install`、`detect.pathGlob` / `detect.exe`；`postInstallCopy` 只按安装目录内的相对路径使用 |
| `%VAR%` | `env` / `addToPath` 中原样写入；执行命令前展开 | `env` / `addToPath` / `postInstall` / `uninstall.commands` / `restoreOnUpdate.list` / `restoreOnUpdate.install` |

`files[].file` 中的版本占位符只适用于 github 源。page / json / yaml 在识别主包版本前就需要匹配文件，应使用固定文字和通配符。github 的 `file` 正则规则与应用包的 `uninstall.name` 正则规则都会把版本值按字面量转义。magnet 文件声明不展开版本占位符，`name` 请写实际保存名。

使用版本占位符时必须已取得相应版本；版本未知时报错，不替换为空串。`direct` 即使跳过存在性探测，各文件展开后的 URL 也必须是绝对 HTTP(S) 地址。文件名去首尾空白后用于重复检查与缓存落盘，大小写不同的同名文件也算重复。`{urlQuery:参数名}` 按参数名精确区分大小写，同名参数重复时取首值；保留值的百分号编码（如 `%26`、`%2B`、`%25`），不解码为 URL 结构字符，也不二次编码；替换值作为字面文本插入，不再解释其内部占位符。

`{installDir}` 与 `%VAR%` 的区别很重要：前者是 winst 自己的路径，后者是对其它环境变量的引用（如 `%JAVA_HOME%\bin`），在 `env` / `addToPath` 中保留下来才能在用户切换版本时自动跟随。

`installArgs` 未写在双引号内的 `{installDir}` / `{installRoot}` 会自动按单个参数加引号；仅展开原模板的占位符，插入路径中的花括号按字面保留。`postInstall` / `uninstall.commands` / `restoreOnUpdate.list` / `restoreOnUpdate.install` 的展开顺序是先展开 `%VAR%`，再替换 `{installDir}` / `{installRoot}`；版本占位符在来源解析阶段已经展开。

### 版本标识器

来源使用 `source.version.kind`；检测与包内派生使用 `versionKind`。这些位置共享以下三种识别器：

| kind | 匹配 | 例子 |
|---|---|---|
| `semver` | `1.2` / `1.2.3` / `1.2.3.4`，可带 `v` 前缀 | `v24.9.0` → `24.9.0` |
| `date` | `2026-09-07` / `2026.09.07` / `20260907` | |
| `digits` | 2 位以上纯数字 | `20326` |

来源的 `source.version.between`，以及检测与包内派生的 `versionBetween`，写成 `[ "前缀", "后缀" ]`；后缀可省略为 `[ "前缀" ]`，表示取到文本末尾。空数组仅在允许该字段的位置按未配置处理；非空数组的前缀不能为空，数组不能多于两项；标记按字面量、区分大小写查找。它适合版本号夹在固定文本里的场合（`["Temurin-", " "]`）。

direct / page 的版本文本识别先按 `version.between` 截取，再按 `version.kind` 提取；两者都没写时不从任意文本猜版本，由该来源的其它有效规则提供版本；page 完全无版本规则时可保留未知版本。github 的 `file` / `releaseTitle` / `releaseBody` 及 detect 使用同一截取与识别组合。json / yaml / magnet 也使用先截取、再识别的同一顺序。`source.version.package` 两个识别字段都不写时才取第一个像版本号的字符串；detect 的无识别规则兜底见「版本检测」。

### 版本改写（`rewrite` / `versionRewrite`）

把上游的版本写法归一成本地比较 / 展示用的写法。三种等价写法，**一条规则只能用一种**，多条写成数组按顺序应用：

```json
[
  {"from": "jdk8u{u}-b{b}", "to": "1.8.0_{u}-b{b}"},
  {"stripPrefix": "jdk-", "stripSuffix": "-beta"},
  {"pattern": "^v", "replace": ""}
]
```

- 模板写法的 `{占位符}` 在 `from` 与 `to` 里同名对应；`to` 写空串 `""` 表示整段去掉
- 同一条规则可先用 `stripPrefix` 去掉开头的文字，再用 `stripSuffix` 去掉末尾的文字。例如上面的规则把 `jdk-21-beta` 改为 `21`。
- 正则写法的 `replace` 沿用 .NET 正则替换语法（`$1` / `${name}` 引用捕获组）
- 单条规则匹配不上时保持原值；规则不保证幂等，只对相应阶段的原始读数应用一次
- 声明了但没有任何有效规则、或一条规则里混用多种写法，清单报错

三处作用域，用途互不重叠：

| 位置 | 作用对象 |
|---|---|
| `source.version.rewrite` | 源侧解析出的版本（tag / 文件名 / 页面 / 接口 / 包内信息） |
| `detect.versionRewrite` | 本机检测出的版本（`registry` / `fileVersion` / `cliVersion` 等全部检测方式） |
| `files[].versionRewrite` | 改写文件模板展开使用的版本，适用于 direct / github / listing / xml 文件和 page / json / yaml 的配套文件。主包及独立取版附件的 `sourceVersion` 仍记录上游原值 |

来源与本机检测各自需要归一时，分别声明对应规则。下载地址、文件名及校验声明在来源解析阶段使用该文件的版本展开；计划中的 `mainExe`、`detect`、复制和命令字段使用来源归一后的软件版本展开。`{tag}` 始终使用发布 tag。来源发生版本改写时，改写前的值保存在解析锁的 `sourceVersion`。

下载新主包时按 `source.version.rewrite` 归一软件版本，存入 `winst.json` 的 `version`。复用主包时直接使用登记值。`source.version.package.file` 选中附件时，新主包的版本取自该附件；以后单独更新附件只更新附件自己的文件记录。

### 版本比较规则

1. 两侧版本分别去掉首尾空白和单个 `v` 或 `V` 前缀，忽略 `+` 后的构建元数据，再分离首个 `-` 后的预发布标识。
2. 核心版本按连续数字串和连续字母串切分，忽略分隔符。
3. 从左到右将相邻的四位年份（`[0-9]{4}`）和英文月份缩写配对。无论哪段在前，都按年、月两个数字段比较。已配对的段不再参与后续配对，其余段保留原样。
4. 逐段比较，数字段按数值比，文字段不区分大小写，缺段补 `0`（`1.0` = `1.0.0`，`1.8.0_504` = `1.8.0.504`）。
5. 核心相同时，预发布版低于正式版。预发布标识按点分段比较，数字按数值且低于文字，文字区分大小写，标识前缀相同时较短者低。

月份段须完整匹配 `Jan`、`Feb`、`Mar`、`Apr`、`May`、`Jun`、`Jul`、`Aug`、`Sep`、`Oct`、`Nov`、`Dec`，不区分大小写，依次对应 `1` 到 `12`。年月识别只影响比较，显示、文件名和缓存索引保留原始版本。

- `Nov2026` = `2026_NOV` = `2026.11`，跨年时 `dec_2026` < `jan_2027`。
- `2025_dec_2026` 先配对 `2025_dec`，按 `2025.12.2026` 比较。
- `1.dec` 缺少相邻年份，`November2026` 使用月份全称，`2026-nov` 中的 `nov` 属于预发布标识，均不转换月份。

## 摘要对象（`source.files[].checksum`）

不声明表示没有作者提供的摘要规则；声明对象时必须选择且只选择一种来源：`value`（固定摘要）、`header`（响应头）、`key`（接口字段）、`xpath`（XML 表达式）、`file`（校验文件地址）、`fileKey`（接口中的校验文件地址字段）或 `fileMatch`（同一接口文件集合里的校验文件）。这些选择字段都必须是非空字符串。

`format` 只与 `file` / `fileKey` / `fileMatch` 搭配，默认 `sha256sums`。页面摘要是例外：只写 `format: "page"`，不再填写任何来源选择字段；可配 `click`，但仅适用于 page 主包且需要下载取址使用 `click` 或 `thenClick`。

```json
{
  "checksum": {"file": "https://example.com/demo-1.2.3.zip.sha512", "format": "sha512"}
}
```

`checksum.file` 接受完整 HTTP(S) 地址或同目录校验文件名。先展开版本与 `{urlQuery:参数名}` 占位符并去掉首尾空白。完整地址按展开后的填写值使用；只写文件名时，按**本项下载 URL 的所在目录**补全：主包用主包 URL，配套文件用各自 URL。基准是来源解析器得到的下载地址，不是下载网页或接口地址，也不会为补全地址额外追踪下载重定向；主下载地址的查询参数和片段不会自动继承。

例如下面的文件项会读取 `https://example.com/releases/1.2.3/demo-1.2.3.zip.sha512`：

```json
{
  "url": "https://example.com/releases/1.2.3/demo-1.2.3.zip",
  "checksum": {"file": "demo-1.2.3.zip.sha512", "format": "sha512"}
}
```

也可填写 `SHA256SUMS` 这类同目录文件名，格式默认 `sha256sums`。文件名按 URL 编码规则解释；解码后不能是 `.` / `..`，不能含 `/`、`\`、`:`、`?`、`#` 或控制字符，否则解析报错；不支持相对目录路径。非 HTTP(S) 的完整校验地址同样报错。`magnet` 和启用 `thenPasteUrl` 的主包必须填写完整 HTTP(S) 校验地址，后者还禁止使用 `{urlQuery:参数名}`。校验文件不在同目录，或校验接口需要独立查询参数时，应填写完整地址；需要复用下载地址参数时可在完整地址中显式使用 `{urlQuery:参数名}`。文件名补全同样适用于兼容字段 `hashFile`，不适用于接口返回的 `checksum.fileKey` / `checksum.fileMatch` 地址。

固定摘要、响应头和 XML 摘要字段使用十六进制。JSON / YAML 主包的 `checksum.key` 默认为十六进制，填写 `checksum.encoding: "base64"` 可读取标准 Base64。解码后按字节数识别算法，16、20、32、64 字节分别对应 MD5、SHA1、SHA256、SHA512。全部字段及适用位置见下一节。

### 不同来源怎样选记录

| 来源 | 候选选择 | 找不到目标文件时 |
|---|---|---|
| listing | 过滤后按版本或文本从高到低选候选 | 探测确认缺失时继续试下一项，具体规则见 [listing 源](#listing-源) |
| JSON / YAML | 简单扁平响应默认取第一个合适项；`version.sort` 选择唯一最高父发布；非空文件 `itemsKey` 要求唯一父发布与唯一子文件 | 选定最高父发布后缺文件即报错，不尝试低版本 |
| XML | `itemsKey` + `match` 或 XPath 必须选出唯一父记录；文件记录也必须唯一 | 无匹配或多匹配均报错，不按顺序取首个，不自动挑最高版本 |

page / json / yaml 的 `file` 和接口的 `checksum.fileMatch` 都可能匹配完整地址。按架构筛选时，应把架构词限定到文件名，避免误匹配目录中的 `x64`。启用 `thenPasteUrl` 时，`file` 仅匹配源文件名。

JSON / YAML 和 XML 的 `match` 均去掉字段值和期望文本的首尾空白后做完整比较。JSON / YAML 忽略大小写，XML 区分大小写。

## 文件级属性

主包是 `source.files[0]`，第 2 项起是配套文件。各文件的 `refresh`、`compare` 和 `maxAgeHours` 独立生效。`installer` 的配套文件只缓存，主包布局由条目级字段控制。

| 字段 | 默认 | 说明 |
|---|---|---|
| `url` | 无 | 下载地址或模板。direct、github、listing 可用于主包及配套文件，page、json、yaml、xml 仅用于配套文件。magnet 的每个文件都须填写完整磁力链接 |
| `file` | 无 | github 按资产文件名匹配。page 主包按完整 URL 或文件名匹配，启用 `thenPasteUrl` 时只匹配源文件名。json / yaml 主包可搭配 `urlKey` 按完整 URL 或文件名筛选。匹配语法见[通用匹配规则](#通用匹配规则) |
| `urlKey` | — | `json` / `yaml` 主包或 `xml` 文件：存放下载地址的字段路径；XML 相对于本项选中的文件记录，结果必须唯一非空；与 `urlXPath` 互斥 |
| `urlXPath` | 空 = 未配置 | 仅 `xml`：相对于本项文件记录读取下载地址的 XPath，与 `urlKey` 互斥；主包必须选择其一，配套文件还可写 `url`；结果须唯一非空，相对地址必须配 `source.baseUrl`，详见「xml 源」 |
| `itemsKey` | 父记录本身 | 字符串；`json` / `yaml` 仅主包可用，相对于父发布取子文件数组或对象；`xml` 主包和配套文件均可用，相对于父记录取子文件节点，再按本项 `match` 筛选；父记录与最终匹配文件均须唯一，详见对应来源 |
| `dest` | 空 = 仅缓存，不落位 | 配套文件的相对落位路径（不能为绝对路径、`.` 或含 `..`）；普通文件填写目标文件名（如 `config.ini`），`extract: true` 时必须填写解压目标目录，否则安装时报错；主包上的 `dest` 忽略并提示 |
| `extract` | `false` | 该文件是压缩包，安装时解压到 `dest`（仅配套文件） |
| `stripTopDir` | `false` | `extract` 时该压缩包自己的剥壳设置 |
| `name` | 空 = 从地址或来源推导 | 下载产物文件名（地址里带不出文件名时用；magnet 源也可覆盖 `dn`）；github 的 `file` 使用实际资产名。同一条目的全部下载产物必须使用不重复的文件名（Windows 不区分大小写），否则报「下载文件名重复」。`winst-download`、`.tasks`、`.local` 与以 `.fdownloading` 结尾的名称由下载暂存使用，声明这些名称会报「下载文件名与下载暂存路径冲突」。下载目标为 `.exe` 时，引擎交回的文件也须以 `.exe` 结尾。下载引擎按单层文件名使用它：不能含 `\` / `/`、`.` / `..`、保留设备名或超过 100 字符，规划时无法使用会报「下载信息不完整（文件名不合法或地址为空）」 |
| `checksum.header` | 无；选用时须非空 | HTTP 来源可用，magnet 和启用 `thenPasteUrl` 的主包不支持。对最终下载地址发 HEAD，以指定响应头作为摘要；与其它摘要来源互斥，不能配校验文件格式。响应头必须是非空十六进制摘要，长度只接受 32（MD5）/ 40（SHA1）/ 64（SHA256）/ 128（SHA512）；请求失败、缺头或格式非法时条目解析失败。解析结果保存取得的摘要，下载后按该摘要校验；package 来源用此摘要与本地包实际摘要判断远端有无新包，本地缺包时无法比较。已存在包按摘要一致复用、不一致重取，不因地址变化强制重取 |
| `checksum.value` | 无；选用时须非空 | 固定摘要。算法由长度推断：32 → MD5，40 → SHA1，64 → SHA256，128 → SHA512；长度必须为 32 / 40 / 64 / 128 且内容为十六进制；不能与其它摘要来源混写 |
| `checksum.file` | 无；选用时须非空 | 外部校验文件的完整 HTTP(S) 地址或同目录文件名；文件名按本项下载 URL 的目录补全，不继承查询参数或片段，magnet 和启用 `thenPasteUrl` 的主包必须写完整地址，详见「摘要对象」；可配 `checksum.format`，默认 `sha256sums`；不能与其它摘要来源混写 |
| `checksum.format` | 校验文件默认 `sha256sums` | 校验值的提取方式，见下方枚举；`checksum.fileKey` / `checksum.fileMatch` 取得的地址同样适用 |
| `checksum.key` | 无；选用时须非空 | `json` / `yaml` 主包或 `xml` 文件的摘要字段路径；相对于选中的文件项。默认读取十六进制摘要，长度为 32 / 40 / 64 / 128 字符。XML 要求结果唯一非空，且与 `checksum.xpath` 互斥 |
| `checksum.encoding` | `hex` | 仅 `json` / `yaml` 主包的 `checksum.key` 可用。`hex` 读取十六进制文本，`base64` 解码标准 Base64。所得摘要必须为 16、20、32 或 64 字节，分别对应 MD5、SHA1、SHA256、SHA512。编码名、编码内容或长度无效时，条目解析失败。与其它摘要来源搭配也会报错 |
| `checksum.xpath` | 无；选用时须非空 | 仅 `xml`：相对于本项文件记录读取摘要的 XPath，与 `checksum.key` 互斥；结果须唯一非空，必须为 32 / 40 / 64 / 128 位十六进制，分别对应 MD5 / SHA1 / SHA256 / SHA512；不能与其它摘要来源同写 |
| `checksum.fileKey` | 无；选用时须非空 | 仅 `json` / `yaml` 主包：文件项里校验文件地址的字段名；声明 `itemsKey` 时相对于子文件，字段缺失即报错，可配 `checksum.format` |
| `checksum.click` | 不额外点击 | 仅 page 主包的 `format: "page"`；条件步骤数组，字段与页面 `click` 相同；必须搭配 `source.click` 或 `source.thenClick`，与兼容的 `source.hashClick` 互斥 |
| `checksum.fileMatch` | 无；选用时须非空 | 仅 `json` / `yaml` 主包：字符串，去首尾空白后非空时必须配非空 `itemsKey`，与非空 `checksum.file` / `checksum.fileKey` 互斥；在选中父发布的同一子文件集合中，用本项 `urlKey` 取得地址并按完整地址或文件名选择唯一校验文件；无匹配或多匹配报错。可配 `checksum.format`，默认 `sha256sums`；不能与其它摘要来源同写 |
| `match` | 不过滤 | 对象，按文件项字段路径比较期望文本，所有条件都必须满足，不使用通用匹配规则。JSON / YAML 仅主包可用，去首尾空白后比较，不区分大小写；XML 主包与配套文件均可用，键为普通字段路径、值必须为字符串，去首尾空白后区分大小写比较，缺字段排除候选，多节点报错 |
| `refresh` | 未声明 | 先按文件自己的版本复用；显式 `auto` 则执行摘要 / HTTP 新鲜度判定，两者不等价，见下方枚举 |
| `maxAgeHours` | `168` | `ttl` / `auto` 的 TTL 兜底；声明时必须为正整数，非法值报错 |
| `compare` | `auto`（无摘要时比较最后修改时间 + 大小） | 远端文件的比对判据，见下方枚举；空值按 `auto`；无法识别的词报错 |
| `versionListUrl` | 空 | 该配套文件独立去版本列表页找最新版（不跟随主包版本节奏）；只支持 `url` 模板定位的文件 |
| `versionKind` | 空 = 用 `source.version.kind` | 配合 `versionListUrl` 收集候选；此时本文件或 source 层必须至少写一处。来源版本规则不允许 `kind` 时（如 XML 或 JSON / YAML 已使用 `version.key`），须在配套文件上显式填写 `versionKind` |
| `versionFilter` | 空 | `versionListUrl` 的候选过滤，见[通用匹配规则](#通用匹配规则) |
| `versionRewrite` | 不改写 | 只作用于当前文件的模板展开，适用范围见「版本改写」 |

`url`、`urlKey` 分别与 `file` 互斥；`url` 与 `urlKey` 也互斥，同时写会报错。**例外是 json / yaml 主包的 `urlKey` + `file`，这是允许且常用的组合**：前者定位接口字段，后者筛选候选条目。`urlKey` 只用于 `json` / `yaml` / `xml` 源；`urlXPath` 只用于 `xml` 源，并与同一文件的 `url` / `urlKey` / `file` 互斥。XML 的 `urlKey` 不能搭配 `file`。page 主包不能写 `url`，只能写 `file`；xml 主包必须写 `urlKey` 或 `urlXPath`；各来源具体必填组合见前文。

`versionListUrl` 的列表页地址可用主包版本展开 `{version}` / `{versionMajor}` / `{versionMinor}`；候选经 `versionFilter` 后按版本从高到低探测最终文件地址，最多探测 8 个。探测确认缺失（`404` / `410`）、或取得的最终地址经 URL 解码后不含本候选的文件版本（忽略大小写）时尝试下一项。结果未知时采用该候选并记录提示。`source.skipExistsCheck: true` 直接采用首个候选。它只适用于 listing / page / json / yaml / xml 第 2 项起的 `url` 配套文件；direct 不读取它，主包、json / yaml 的 `urlKey` 地址和 xml 的 `urlKey` / `urlXPath` 地址不能使用。xml 中 `urlKey` 或 `urlXPath` 与 `versionListUrl` 同时配置会报错。github 的 `url` 项不读取它，`file` 项虽会进入独立列表解析，但随后仍因定位不是 `url` 而报错，所以 github 条目不要使用 `versionListUrl`。

`checksum.format` 的全部取值：

| 取值 | 含义 |
|---|---|
| `sha256sums` | 逐行读取 `<摘要>  <文件名>`，按末级文件名匹配，忽略大小写。同名文件有不同摘要时报错（默认格式） |
| `sha512sums` | 同上，SHA-512 |
| `sha1sums` | 同上，SHA-1 |
| `md5sums` | 同上，MD5 |
| `sha256` | 取文件中第一串符合 SHA-256 长度的独立十六进制字符（64 位），用于检查安装包 |
| `sha512` | 同上，取第一串 128 位十六进制字符 |
| `sha1` | 同上，取第一串 40 位十六进制字符 |
| `md5` | 同上，取第一串 32 位十六进制字符 |
| `digest` | 按完整文件名字段或链接路径中的文件名匹配，在同一文本行或 HTML 条目内取后面最近的摘要；不接受其它文件名的前后缀命中。表格按整行处理，遇到另一安装包文件名停止。长度 32 / 40 / 64 / 128 分别为 MD5 / SHA-1 / SHA-256 / SHA-512；没有摘要或同一文件对应多个不同摘要时报错 |
| `re:<正则>` | 自定义正则提取，命名组 `h` 或第 1 捕获组 |
| `page` | 仅适用于 `page` 源的主包。声明 `source.files[0].checksum.click` 时须搭配 `click` 或 `thenClick`。取址成功后按该配置点击并从可见文案读取唯一的 32 / 40 / 64 / 128 位十六进制摘要。校验优先采用按 `digest` 相同条目边界就近提取的摘要，提取失败时采用点击取得的摘要。未声明 `checksum.click` 时只做就近提取。不能与 `checksum.value` 同写 |

如果校验文件列出了多个安装包，请按文件名查找。例如，SHA-256 文件中有多项时使用 `sha256sums`。默认按本地保存名匹配，启用 `thenPasteUrl` 的主包按中转页链接中的源文件名匹配。

### 缓存复用与重新下载

安装和仅下载共用以下规则。已有同名缓存时，先检查来源。切换软件源或切换 `thenPasteUrl` 模式后，已知来源不同的文件必须按当前声明独立校验，缺少摘要时需重新取包。

- 未声明 `refresh` 且 `compare` 为默认值时，优先比较此文件的上游版本与缓存的 `sourceVersion`。不同则重取，相同则忽略地址和 HTTP 校验器的变化。已声明的摘要仍需校验。`checksum.header` 直接使用解析时取得的摘要和显式比较项，不因版本或地址变化单独触发重取。
- 主包记录来源明确提供的版本，包内取版时留空。配套文件仅在通过 `versionListUrl` 独立取版时记录自身版本。缺少可比较的版本时，继续按地址、摘要和新鲜度判定。
- 地址按完整字符串区分大小写比较，包括路径和查询参数。地址变化通常需要重取。`click` / `thenClick` 取得的主包地址变化时，同源同名文件可按摘要或远端判据确认。启用 `thenPasteUrl` 且已声明摘要时，中转页地址变化本身不会触发重取。
- 联网制作完整套件时，同版本也要核对远端判据。无法确认时重新取包。手动粘贴模式下，未声明摘要且采用默认版本优先规则的主包可按同一来源的明确版本复用。

显式设置 `refresh` 会关闭版本优先判定。以下取值控制**没有声明摘要**时的联网缓存策略，忽略大小写、空格、`-` 和 `_`。空值或无法识别的值会报错。有摘要时优先校验，`always` 也不会强制重取已经通过校验的文件，`ifMissing` 也不能跳过校验。

| 取值 | 行为 |
|---|---|
| `auto` | 按 `compare` 联网确认，无法确认时，若上次确认仍在 `maxAgeHours` 内则提示并复用，否则重取 |
| `always` | 每次都重新下载 |
| `ifMissing` | 地址与缓存记录一致且文件存在时复用，不做新鲜度确认 |
| `check` | 必须取得可比较的远端信息，无法确认时重取，不按缓存有效期复用 |
| `ttl` | 距上次确认未超 `maxAgeHours` 则命中，否则联网确认一次 |

`compare` 的全部取值（大小写、`-` 与 `_` 不敏感；可用 `,` / `;` / `|` / 空白分隔组合，只比列出的项）：

| 取值 | 行为 |
|---|---|
| `auto`（默认） | 比 `Last-Modified` + 文件大小（记录里有哪项比哪项）。`ETag` 在不少主机上阶段性漂移，不作为默认判据 |
| `size` | 只比文件大小——主机 `Last-Modified` 也会漂移时用（如 `dl.google.com`） |
| `etag` | 比 `ETag`；需要按主机提供的实体标识判断时显式写 |
| `lastModified` | 比 `Last-Modified`；别名 `lm` |
| `checksum` | 别名 `hash` / `fingerprint`。使用外部校验文件时强制重取它并与本地摘要比对。直接提供或解析出的摘要按已有值校验。没有声明任何摘要时，`--verbose` 会提示缺少校验信息 |

`"compare": "lastModified,size"` 选择与无摘要时 `auto` 相同的字段，但会关闭版本优先判定。`"compare": "etag,size"` 选择 ETag 与大小。`auto` 请单独使用。

声明摘要时先校验摘要。默认 `auto` 在摘要一致后直接复用，显式 HTTP 判据则继续比较。可用判据中任一发生变化即重取。普通下载地址无法提供其它可比较信息、但摘要已通过时仍可复用。启用 `thenPasteUrl` 的主包无法提供 HTTP 文件信息，只要需要比较这些信息就会重新取包，建议使用默认值或单独指定 `checksum`。

外部校验文件的期望摘要在声明指纹匹配时可复用。显式指定 `checksum`、联网制作完整套件或重新下载软件包时，会重新读取校验文件。无法识别的比较项会使条目解析失败。

安装包下载后，`winst.json` 同时保存远端期望摘要 `expectedHash` 和本地计算摘要 `hashes` / `manifestHashes`。离线时可复用同一软件源下与当前声明指纹匹配的远端期望摘要。已有缓存文件记录缺少来源名或来源名为空白时，按官方源 `dsx42/winst-manifest` 处理。检查安装包时，如果以前用同一种方法算过，winst 会直接使用保存的结果。手动替换了安装包，也要更新或清除它的缓存记录。在线发现不一致则重新下载，离线则保留原文件并报错；缺少匹配的远端期望摘要时需联网补取，离线明确报错。新下载的文件在写入缓存前按声明校验。

期望摘要来自清单或缓存索引；同时修改文件与其期望摘要的人仍可伪造一致的结果。未声明校验的包按新鲜度规则处理。详细格式和复用条件见 [缓存索引](data-files.md#winstjson缓存索引)。

## 命令条目

`postInstall` 与 `uninstall.commands` 共用同一结构：

| 字段 | 默认 | 说明 |
|---|---|---|
| `exe` | 必填 | 可执行文件；相对路径按安装目录解析，支持 `{installDir}` / `{installRoot}` / `{version}` 与 `%VAR%`；缺少或空白 `exe` 时，清单解析报含规则下标的字段错误，路径含双引号或控制字符、文件不存在时执行失败 |
| `args` | 空 | 命令行片段（允许带引号）；不允许换行等控制字符 |
| `timeoutSec` | `600` | 超时秒数。取值为正整数，最长等待 `2147483` 秒。超时按进程树结束并判为该步失败 |
| `requireAdmin` | `false` | 为真时先检查当前进程是否管理员，不是则明确报错、不执行 |

`postInstall` 和 `uninstall.commands` 都接受退出码 `0`、`1641` 和 `3010`。后两者表示已发起重启或需重启才能完成。其它退出码或无法读取退出码均视为失败。`uninstall.commands` 在删目录或运行官方卸载器前执行，失败即中止卸载，`--force` 跳过这些命令。

## 更新后恢复软件包（`restoreOnUpdate`）

仅 `portable` 可用。省略此对象即不采集、不恢复。启用时须同时提供 `list` 和 `install` 两个命令对象。更新或重装前，winst 用旧版程序执行 `list`。没有台账但旧目录里仍有主程序时也会采集。若采集到待恢复项，`--offline` 会在替换旧目录前停止更新。

主程序落位、普通 `postInstall` 成功后，winst 按 `install` 的规则恢复软件包，再执行 `list` 核对版本。没有旧安装或待恢复项时跳过恢复。执行时机和失败处理见[安装流程](install-flows.md#5-安装后命令)。

`list` 和 `install` 都支持[命令条目](#命令条目)的 `exe`（必填）、`args`（默认空）、`timeoutSec`（默认 `600` 秒，按每次调用计算）、`requireAdmin`（默认 `false`）。查询与恢复命令都要求退出码为 `0`。相对 `exe` 路径必须位于当前安装目录下，不能使用 `..` 或通配符。`args` 需要引号时由作者加上，双引号须成对闭合。

### 查询命令 list

查询命令应当只读、支持离线和重复执行，标准输出须为有效的 JSON。查询范围应限定在本次替换的安装目录，避免把用户目录、其他运行时或虚拟环境中的包一并恢复。

| 字段 | 默认 | 说明 |
|---|---|---|
| `jsonPath` | 根节点 | 选取数组。根节点就是数组时省略 |
| `where` | 不筛选 | 对象。键为相对数组成员的字段路径，值为字符串、布尔或数字。各条件须同时精确匹配，`true` 与 `"true"` 不相等。仅采集旧版时筛选，更新后用完整集合判断已存在的包和验证结果 |
| `itemPath` | 当前成员 | 筛选后从每个成员中选取包含 `name` 和 `version` 的对象 |

路径用点分隔，数字段表示数组下标，含点的键名用单引号包住。每个选中的对象须提供 `name` 和 `version`，如 `[{"name":"tool","version":"1.2.3"}]`。两者都须为非空字符串，首尾不含空白，不能含双引号或控制字符。名称不能以 `-` 开头，按区分大小写的方式比较，重名时报错。空数组或筛选后无匹配表示无需恢复。缺少所需字段、路径无效或返回结构错误时报告失败。

### 安装命令 install

| 字段 | 默认 | 说明 |
|---|---|---|
| `type` | `missing` | `missing` 只安装缺失的包。已有同名包即使版本不同也保留。`all` 跳过已有项查询，对采集到的全部项目执行命令。是否强制重装取决于命令参数 |
| `version` | `last` | `last` 由命令选择最新版。`original` 指定采集到的版本，要求实际恢复的软件包版本文本与原值完全相同，不自动改装最新版。`missing` 跳过的已有包无需匹配原版本 |
| `append` | `{}` | 追加参数规则。winst 把每个生成的值作为独立参数追加到 `args` 末尾，空集合不启动命令 |
| `append.lastSuffix` | 空字符串 | 仅 `last` 使用，拼接名称和后缀，例如 `tool` 加 `@latest` |
| `append.versionSeparator` | 无 | 仅 `original` 使用且须显式提供非空字符串，按名称、分隔符、原版本拼接，例如 `tool==1.2.3` |
| `append.batch` | `false` | `false` 按项目逐次执行，`true` 把所有项目的参数追加到同一次调用中 |

后缀和分隔符均按字面值处理，不展开占位符或环境变量，不能含双引号或控制字符。后缀和分隔符可以同时声明，`last` 与 `original` 各自只使用其中一项。名称和版本无法保留本地路径、Git 地址或私有源凭据。仅在目标环境能够从正确的源按名称安装这些包时使用。

安装命令应直接调用按参数接收包名的程序。winst 按 Windows 程序的参数规则转义追加值。若交给命令解释器再次解析，包名里的特殊字符可能被当成脚本语法。

下面的条目使用 `npm query` 查询顶层全局包。输出根节点已经是数组，成员包含 `name` 和 `version`。恢复时按名称跳过新版自带的包，为每个缺失的包追加 `@latest`。安装命令末尾的 `--` 表示后续参数都是包名。

```json
{
  "id": "DemoNode",
  "type": "portable",
  "source": {
    "kind": "direct",
    "version": {"value": "1.2.3"},
    "files": [{"url": "https://example.com/demo-node.zip"}]
  },
  "mainExe": "node.exe",
  "restoreOnUpdate": {
    "list": {
      "exe": "node.exe",
      "args": "\"{installDir}\\node_modules\\npm\\bin\\npm-cli.js\" query -g --prefix \"{installDir}\" \":root > *\""
    },
    "install": {
      "type": "missing",
      "version": "last",
      "exe": "node.exe",
      "args": "\"{installDir}\\node_modules\\npm\\bin\\npm-cli.js\" install -g --prefix \"{installDir}\" --",
      "append": {"lastSuffix": "@latest", "versionSeparator": "@"}
    }
  }
}
```

下面的条目从 `installed` 数组中选取带显式安装标记的项目，再读取各自的 `metadata.name` 和 `metadata.version`。示例假设压缩包根目录包含解释器和 pip 模块。`requested` 也可能标记随软件预装的包，`missing` 会保留新版已经提供的同名包。

```json
{
  "id": "DemoPython",
  "type": "portable",
  "source": {
    "kind": "direct",
    "version": {"value": "1.2.3"},
    "files": [{"url": "https://example.com/demo-python.zip"}]
  },
  "stripTopDir": false,
  "postInstall": [{"exe": "python.exe", "args": "-I -m pip install --upgrade --force-reinstall pip"}],
  "restoreOnUpdate": {
    "list": {
      "exe": "python.exe",
      "args": "-I -m pip inspect --path \"{installDir}\\Lib\\site-packages\"",
      "jsonPath": "installed",
      "where": {"requested": true},
      "itemPath": "metadata"
    },
    "install": {
      "type": "missing",
      "version": "original",
      "exe": "python.exe",
      "args": "-I -m pip install --upgrade",
      "append": {"versionSeparator": "==", "batch": true}
    }
  },
  "mainExe": "python.exe"
}
```

## 版本检测（`detect`）

`detect.method` 决定怎么读本机已装版本。**全部取值**：

| `method` | 版本来源 | 该方式用到的字段 | 说明 |
|---|---|---|---|
| `none`（默认，`installer` 除外） | 不检测 | — | 显式 `install` 不会因检测到同版而跳过。`update` 仍可利用台账中的版本判断是否有更新 |
| `registry` | 系统卸载记录（HKLM / HKCU 的 `Uninstall` 键） | `name` | `installer` 未声明 `detect` 时的默认值，`name` 自动生成为 `*<name>*` |
| `fileVersion` | 文件的版本资源 | `pathGlob` | 取 `FileVersion` / `ProductVersion`；无有效字符串且数值体全零时视为没有版本资源，明确声明的零版本仍有效；字符串与数值体不一致时以数值体为准（除非字符串是它的数字前缀） |
| `markerFile` | 标记文件的内容 | `pathGlob` | 文件内容常就是版本号本身 |
| `jsonFile` | JSON 文件里的字段 | `pathGlob`、`jsonKey` | 从 `pathGlob` 命中的文件里取 `jsonKey` 字段 |
| `appx` | 系统应用包记录 | `name` | 按包名规则匹配；检测使用单条字符串规则，卸载规则才可为数组 |
| `cliVersion` | 运行程序取版本 | `exe`、`versionArgs` | `exe` 未写时用 `mainExe`；程序必须把版本写到 stdout / stderr（直接写控制台的拿不到） |

`detect.name` 同时用于系统安装记录的产品身份：即使 `installer` 用 `jsonFile` / `fileVersion` 读取版本，也可填写它定位注册表记录、实际安装目录和官方卸载器。`uninstall.name` 仅用于应用包，不能代替注册表身份规则。

`detect` 的公共字段：

| 字段 | 默认 | 说明 | 适用 method |
|---|---|---|---|
| `method` | 见条目字段表 | `none` / `registry` / `fileVersion` / `markerFile` / `jsonFile` / `appx` / `cliVersion` | 全部 |
| `name` | `registry` 未写时按 `*<name>*` 推导；`appx` 无默认 | `registry` 比 `DisplayName`，`appx` 比包名；写法见[通用匹配规则](#通用匹配规则)；`appx` 检测只接受单条字符串规则 | `registry` / `appx` 读版本；其它 installer 检测方式可用于系统身份定位 |
| `pathGlob` | `fileVersion` 缺省时取安装后的主程序；其它方式无默认 | 文件定位通配（支持 `{installDir}` / `{installRoot}`）；相对路径以安装目录为根，不依赖当前工作目录，拒绝 `..` 越界；缺少安装目录时明确报错；`file` 使用主包落位名，匹配的 `postInstallCopy` 移动规则改名后使用完整目标相对路径；无主程序可推导时报错。命中多个时逐个读取，取版本最高的那个 | `fileVersion` / `markerFile` / `jsonFile` |
| `jsonKey` | 空 | JSON 里的版本字段名（支持点分嵌套） | `jsonFile` |
| `exe` | `mainExe` | 要运行的程序（相对安装目录或绝对路径） | `cliVersion` |
| `versionArgs` | 空或未写时 = `-v` | 取版本时传给程序的完整参数模板（如 `--version` 或 `--config "a b"`）；允许配对双引号，拒绝控制字符及未闭合双引号 | `cliVersion` |
| `versionKind` | 空 | 从原始文本里识别版本的识别器 | 除 `none` 外全部 |
| `versionBetween` | `[]` | 按前缀和可选后缀截取版本 | 除 `none` 外全部 |
| `versionRewrite` | 空 | 归一化检测结果 | 除 `none` 外全部 |

约束：

- `detect.method` 大小写不敏感；非空值不在上表枚举中时，报「不支持的 detect.method」并使条目解析失败
- `detect.exe` 的相对路径以安装目录为根并拒绝 `..` 越界；绝对路径保留显式指定能力。
- `detect.exe` 只对 `cliVersion` 有效；`method` 是别的时写了会报错（要求改用 `pathGlob`）
- `detect.name` 与 `detect.versionKind` 会在清单解析期编译校验，写错即条目解析失败
- 未声明 `versionKind` / `versionBetween` 时，原始文本整体像单行版本号就原样采用；否则按 `semver` → `date` → `digits` 找第一个像版本号的内容。`markerFile` 即使声明了识别规则但未命中，也执行这个兜底；其它方式不兜底。
- `cliVersion` 在一个独立隐藏进程里运行，`stdin` 立即关闭；先读 `stdout`，未识别再读 `stderr`，直接写控制台而不走重定向的输出拿不到。运行超时固定 10 秒，会连同子进程一起结束。
- `registry` / `fileVersion` / `markerFile` / `jsonFile` 以最高检出版本作为本机版本。只有严格较低且未被识别为另一产品的版本才记为旧版本。`registry` 同时命中非 MSI 和 MSI 记录时只用非 MSI 记录取版。`appx` 只取版本最高的包。详见[版本检测](install-flows.md#版本检测)。
- 安装 / 更新对 `registry` / `appx` 按当前名称规则查询系统记录：完整查询成功但没有匹配时，不采用旧台账版本阻止安装；版本可读时，更新比较使用本次检测值。身份命中但版本不可读时，更新比较保留有效台账版本；台账也没有有效版本时，普通更新跳过并提示，显式 `--force` 可继续，检查模式列为「无法比较」。权限或枚举失败会明确提示并中止该软件的安装 / 更新，不按未安装处理；实际更新计为失败并返回退出码 `3`，检查模式列为「无法比较」。
- 更新检查在本机版本未知时按当前 `registry` / `appx` 检测定义重新识别并更正台账。`source.version.from: "package"` 的主包经文件比对确认未变、缓存包版本已知时，以缓存包版本为目标。本机版本较低时可更新，同版时跳过主包，较高时保留本机版本。远端主包已变化时，检查将该软件列为可更新，并提示版本待确认。执行更新时下载主包、读取版本，再按版本比较结果决定是否安装。文件比对无结论，或主包未变但缺少可比较版本时，检查提示待确认。`--force` 允许重装。

名称规则必须限定同一产品和可比较的版本体系，不能把名称相近的软件或不同包家族一起比较：

- Windows App Runtime 的 1.x 应用包使用内部编号（如 `8000.x`），2.x 使用产品版本（如 `2.6.4.0`），两者不能直接比较。面向 2.x 及后续主系列的条目，用 `Microsoft.WindowsAppRuntime.{versionMajor}` 精确匹配目标主系列的正式版 framework 包；目标版本 `2.6.4` 展开为 `Microsoft.WindowsAppRuntime.2`。只有 1.x、其它主系列或预览通道时不算已安装该目标系列，因此会安装目标系列；同机的其它系列仍可保留。1.x 的包名包含主次版本（如 `Microsoft.WindowsAppRuntime.1.8`），若单独维护 1.x 条目，应填写对应的完整包名，不能套用仅主版本占位符的规则。命名及版本编码依据 [微软的应用包规范](https://github.com/microsoft/WindowsAppSDK/blob/main/specs/Deployment/MSIXPackageVersioning.md)。
- 微信的 `*微信*` 会同时命中「企业微信」。用 `product:微信|WeChat|Weixin` 只接受列出的完整产品名，以及可选的空白和数字版本后缀。`detect.name` 同时用于注册表版本检测、实际安装目录解析、修复扫描和注册表卸载名称规则，因而这些路径都排除企业微信。

以下是可直接放入相应条目的检测定义：

```json
{
  "detect": {"method": "appx", "name": "Microsoft.WindowsAppRuntime.{versionMajor}"}
}
```

```json
{
  "detect": {"method": "registry", "name": "product:微信|WeChat|Weixin"}
}
```

## 卸载定义（`uninstall`）

| 字段 | 默认 | 说明 |
|---|---|---|
| `commands` | `[]` | 卸载命令（结构同「命令条目」）；在删目录 / 跑官方卸载器之前执行，失败即中止，`--force` 跳过 |
| `name` | 未写时 = `detect.name` | `appx` 卸载时的包名规则，见[通用匹配规则](#通用匹配规则)；可为字符串或字符串数组，逐条展开 `{version}` / `{versionMajor}` / `{versionMinor}` 后编译，命中任意一条即纳入卸载范围；仅卸载应用包时读取 |
| `args` | 空 | 仅 `installer` 的注册表卸载。追加到官方卸载命令后，支持版本占位符，参数中的 `%VAR%` 交给卸载器处理。应用包卸载不使用它。与根级 `uninstallArgs` 互斥 |

例如已确认官方卸载器支持 `/S` 参数时，在条目里写：

```json
{
  "uninstall": { "args": "/S" }
}
```

`uninstall` 接受 `commands`、`name` 与 `args`：删目录要回收哪些环境变量 / PATH 项由 `env` / `addToPath` 自动推导，不从这里读取。

`uninstall.name` 中的版本占位符取当前解析出的软件版本，展开结果写入解析锁和安装台账卸载快照；`re:` 规则里的版本值按正则字面量插入。声明版本占位符但没有可用版本时，条目解析报错，不会把占位符替换为空串后继续匹配。展开前后必须保持同一种匹配器，版本值不能把普通通配改成 `re:`、`product:` 或 `preset:`，发生变化时报「uninstall.name 的版本占位符不能改变匹配规则类型」。

应用包条目必须能从 `uninstall.name` 或默认的 `detect.name` 得到至少一条非空规则：空数组报「uninstall.name 至少需要一条名称规则」，空白项、非字符串项和无法编译的规则都会使条目解析失败。版本占位符区分大小写；非 `re:` 规则中的未知字母占位符会报不支持，`re:` 中拼错的 `{version...}` 模板也会报错，合法正则量词和 Unicode 属性不受影响。`product:` 规则不允许版本占位符的值包含 `|`，否则报错，避免把版本内容解释为新的产品别名。

面向 Windows App Runtime 2.x 及后续主系列的正式版条目，Framework、Main 和 DDLM 的卸载规则限定系列和通道，并明确列入正式版共享 Singleton：

```json
{
  "uninstall": {
    "name": [
      "Microsoft.WindowsAppRuntime.{versionMajor}",
      "MicrosoftCorporationII.WinAppRuntime.Main.{versionMajor}",
      "MicrosoftCorporationII.WinAppRuntime.Singleton",
      "Microsoft.WinAppRuntime.DDLM.{versionMajor}.*-x6",
      "Microsoft.WinAppRuntime.DDLM.{versionMajor}.*-x8",
      "Microsoft.WinAppRuntime.DDLM.{versionMajor}.*-a6"
    ]
  }
}
```

例如版本 `2.6.4` 展开后，Framework 和 Main 精确匹配主系列 `2`；DDLM 必须属于主系列 `2`，并以正式架构后缀 `-x6` / `-x8` / `-a6` 结束，不接受其后的预览或实验通道后缀。共享 Singleton 使用不带版本号、无通配符的完整包名，只匹配正式通道。该规则不匹配其它主系列的独立包和预览包，但会卸载跨系列共享的正式 Singleton，可能影响其它系列使用它的应用。

卸载与安装后旧包清理共用这组范围；完整卸载会处理所有匹配包，旧包清理仅移除版本低于本次检出版本的匹配包。包的系列和通道归属由名称规则确定，不能依靠内部版本号大小推断。

调整清单卸载范围后，已有台账仍优先使用原卸载快照。先用 `winst info WindowsAppRuntime --force` 定向重新解析该条目，再运行 `winst repair --offline`，使用现有解析锁扫描而不重新刷新其它软件；扫描来源与台账登记来源一致、系统记录完整查询成功并确认产品身份和版本后，才尝试同步台账快照中的名称规则。已有卸载方式与当前清单不同时保留原规则。应用包还要求解析锁版本与本机检出版本的文本完全一致（包括末尾的 `.0`），否则保留原规则并提示，避免把新版本已展开的名称写入旧版本台账。应在卸载前核对确认页展示的范围。

卸载方式由 `type`、主包扩展名和 `detect.method` 决定，清单不能直接指定内部方法名。

| 内部方法 | 触发条件 |
|---|---|
| `portable-dir` | `portable` / `file` 条目：删安装目录 + 回收系统项 |
| `registry` | `installer` 条目：实时回读注册表并运行官方卸载器 |
| `appx` | `installer` 的主包是应用包，或该类型的 `detect.method` 为 `appx`，卸载时从系统应用包记录移除 |
| `clean-cache` | `download` 条目：删除已下载的软件包 |
| `record-only` | 不是 winst 安装、且软件源里没有卸载定义：只移除安装记录 |

## 包内版本派生（`source.version.package`）

安装包的文件版本信息不可信时（如 Chrome 离线安装器的 `FileVersion` 与包内真实版本不一致），声明它让 winst 用 7-Zip（`7-Zip-CLI` 引擎）读包内结构派生版本。**必须配合 `source.version.from: "package"`**。

```json
{
  "source": {
    "kind": "direct",
    "files": [{"url": "https://example.com/ChromeStandaloneSetup64.exe"}],
    "version": {
      "from": "package",
      "package": {
        "file": "*.exe",
        "inner": "updater.7z",
        "path": "*_chrome_installer.exe",
        "versionKind": "semver",
        "versionBetween": ["v", " "]
      }
    }
  }
}
```

| 字段 | 必填 | 说明 |
|---|---|---|
| `path` | 是 | 最内层压缩包里的条目路径通配（取第一个命中）；尾部 `\` / `/` 表示只匹配目录，否则只匹配文件 |
| `file` | 否 | 按文件名通配选择本条目声明的主包或附件。命中多个时按文件名排序取首个。省略或没有匹配时使用主包。选中文件缺失时需要取包，离线取包失败时报告缺包 |
| `inner` | 否 | 外层包里需要先取出的内层压缩包（取第一个命中） |
| `versionKind` | 否 | 从命中条目文件名识别版本的识别器 |
| `versionBetween` | 否 | 按前缀和可选后缀截取版本 |

- 只接受上表五个键；写了别的会报错并列出可用键
- `versionKind` 必须是 `semver` / `date` / `digits` 之一
- 两个识别字段都不写时，按「第一个像版本号的内容」兜底

包内版本派生的 `source.version.package.path` 以 `\` 或 `/` 结尾时只匹配目录，匹配前去掉尾部分隔符，从命中目录的名称识别版本；不带尾部分隔符时只匹配文件。未命中即报错。例如微信安装包可用：

```json
{
  "version": {
    "from": "package",
    "package": {"inner": "install.7z", "path": "[0-9]*.[0-9]*.[0-9]*.[0-9]*\\", "versionKind": "semver"}
  }
}
```

此规格必须搭配 `source.version.from: "package"`；读取 `install.7z` 内版本目录（如 `4.2.0.12`），不使用外层安装器文件名中的版本。

## 源刷新与解析锁

- `winst manifest update` 和菜单中的整源刷新会解析所选源的全部条目。结果存入源元数据的 `apps` 字段。远程源写入 `<pkgDir>\manifests\remote\<源名键>.meta.json`，本地源写入 `<pkgDir>\manifests\local.meta.json`。预览模式只显示结果。
- `install` / `download` 在联网时按目标 id 刷新缺失或过期的条目，再从解析锁读取安装计划。`--offline` / `--dry-run` 跳过自动刷新。
- `winst info <id> --force` 和详情页的 `s` 强制刷新指定 id。按目标检查更新或展示条目时可按 id 刷新，沿用其它条目的已有结果，移除已从源中删除的条目。无指定 id 的列表按有效期刷新，解析过期条目时也补齐新条目。
- 关键字搜索先查解析锁。零命中时会再读一遍各源的清单正文（本地清单文件 / 远程正文缓存，这一步只读本地文件、不联网），按同样的 id / `name` / `description` 子串规则查找；命中就解析这些条目（远程源此时才联网重新取清单）并写回解析锁后重新搜索，最终仍无结果时统一提示「没有找到」——正文里没有、命中的条目解析失败，是同一句提示。正文缓存不存在（从未成功刷新过）的源无从核对；`--offline` / `--dry-run` 跳过这一步
- 每条记录带 `resolvedAt`，用于判断展示用的版本信息是否过期（`manifestTTLHours`）
- 单个条目解析失败时，有上次成功结果则沿用并记录 `lastResolveError`，同时更新 `resolvedAt`。没有可用旧结果则保存 `ok: false` 和 `error`。其它条目继续解析。
- 刷新时按来源规则用 HEAD 探测下载地址。`404` / `410` 通常表示文件缺失，按相应来源的规则尝试下一候选或报错。带 `Cf-Mitigated: challenge` 的拦截响应、网络错误和 `405` 表示无法确认。`skipExistsCheck: true` 只跳过文件存在性探测，读取版本或摘要所需的请求仍会执行。启用 `thenPasteUrl` 的主包始终跳过中转页探测。
- HTTP 请求缓存按方法、URL 和请求头区分，有效期为 10 分钟，进程退出即失效。下载地址探测与文件响应头读取还按代理尝试序列区分，同一次请求的成功响应可以复用。下载地址探测结果另按最终地址校验条件区分。

## 依赖与分组

- `dependencies` 是「安装这个之前需要装什么」，winst 只处理未装 / 可更新的部分，与本体一起确认。本体使用用户已选来源的依赖；每个依赖使用最高可用版本的来源并继续解析该来源的依赖，不合并其它来源的声明
- 编辑安装清单时记录用户选择，安装时补齐依赖。制作离线套件时，目标清单按传递依赖先于本体的顺序写入
- 卸载时列出「哪些已安装软件依赖它」，仅提示、不拦截
- `bundle pack` 会收集依赖闭包
- `group` 只影响展示顺序与分组标题，不参与版本比较和安装流程

## winst 内置使用的条目 id

下列 id 用于自动安装和更新 winst 自身或引擎。提供相应功能的软件源需要保留这些 id。

| id | 用途 | 何时自动安装 |
|---|---|---|
| `winst` | winst 自身（`type: portable`，主程序 `winst.cmd`） | 通过安装入口处理其它软件时，`Confirm-WinstSelf` 在当前进程中检查一次。缺失时尝试安装，已安装时检查更新，预览跳过 |
| `7-Zip-CLI` | 解压引擎，专用目录只落地 `7z.exe` + `7z.dll`；首次引导解压失败时借助系统 7-Zip 解包，缺失则以 `/S` 静默安装；更新时使用旧引擎解包 | 每次解压前（`Confirm-WinstExtractEngine`） |
| `FluxDown-CLI` | 独立下载引擎（`fluxdown.exe`） | 优先使用本机 FluxDown 服务。服务未接单且缺少独立 CLI 时，`Confirm-WinstDownloadEngine` 尝试引导安装。已有 CLI 时可在下载前检查更新 |

这些 id 的引导流程由 winst 内置识别，其它条目按普通软件处理。引擎使用独立目录；离线时缺失引擎不会自动安装。引导的执行顺序、包内文件选择、系统 7-Zip 安装与保留行为见 [下载与解压引擎](install-flows.md#下载与解压引擎)；自身安装见 [winst 自身的安装与更新](install-flows.md#winst-自身的安装与更新)。

## 兼容字段对照

分散字段单独使用时继续支持，推荐示例统一使用右列。新旧写法均须遵守字段类型、适用范围与互斥约束；摘要来源只选一种，不按覆盖优先级取舍。同一组的新对象与左列任一字段同时出现会报错，即使两边的值相同也不选取优先级。对象结构不会自动让不适用于当前来源的字段生效。

| 分散字段 | 推荐位置 |
|---|---|
| 条目 `version` | `source.version.value`，仅 direct |
| `source.versionFrom` | `source.version.from` |
| `source.versionUrl` | `source.version.url`，用于 direct / page 的独立 header / JSON / YAML 版本地址 |
| direct 的 `source.pageUrl`，且 `versionFrom: page` | `source.version.url`；page 来源自己的 `source.pageUrl` 保持不变 |
| `source.versionHeader` | `source.version.header` |
| `source.versionKey` / `source.versionXPath` | `source.version.key` / `source.version.xpath` |
| `source.versionKind` / `source.versionBetween` | `source.version.kind` / `source.version.between` |
| `source.versionFilter` / `source.sort` | `source.version.filter` / `source.version.sort` |
| `source.versionRewrite` / `source.packageVersion` | `source.version.rewrite` / `source.version.package` |
| `files[].hash` / `hashHeader` / `hashKey` / `hashXPath` | `files[].checksum.value` / `header` / `key` / `xpath` |
| `files[].hashFile` / `hashFileKey` / `hashFileMatch` | `files[].checksum.file` / `fileKey` / `fileMatch` |
| `files[].hashFrom` | `files[].checksum.format` |
| `source.hashClick` | `source.files[0].checksum.click`，两者不能同时声明 |
| 根级 `uninstallArgs` | `uninstall.args`，两者不能同时声明 |

`source.follow.versionKey` / `versionFilter` / `sort`、`detect.versionKind` / `versionBetween` / `versionRewrite`、文件级 `versionKind` / `versionFilter` / `versionRewrite` 及包内派生对象里的 `versionKind` / `versionBetween` 直接使用上述字段名。报错中的分散字段名可能来自内部读取步骤，可按本表定位对应的作者字段。

## 常见写错与报错

| 现象 | 原因 |
|---|---|
| `source.version.from 不适用于…` | 该 kind 不支持这个取值，见「下载来源」表 |
| `versionFrom: file 但没有写 versionKind / versionBetween` | github 的 `file` 必须给出识别方式 |
| `source.versionKind 不适用于当前来源和版本读取方式` | github 默认用 tag 当版本，要取文件名里的版本必须显式声明 |
| `source.link 与 source.click 只能写一个` | 两者互斥 |
| `source.hashClick 要和 source.click 或 source.thenClick 搭配` | `checksum.click` 需要无头取址会话；不能单独写在只有 `link` / `thenLink` 的条目上 |
| `source.hashClick 只配合 files[0].hashFrom: "page"` | 声明了 `checksum.click` 但主包没有 `checksum.format: "page"` |
| `source.link 至少要写一个条件` | `source.link` 是空规则；`source.thenLink.link` 为空时也有对应的明确报错 |
| `urlKey（接口字段）只能用在 JSON / YAML / XML 接口源` | `urlKey` 只用于 json / yaml / xml 源 |
| `urlXPath 只用于 XML 源，且不能与 url / urlKey / file 同时配置` | `urlXPath` 是 xml 专属，且与同一文件的其它定位字段互斥 |
| XML 的字段路径或 XPath 没有匹配或匹配多个节点 | 父记录与文件记录筛选结果必须唯一；取值字段也必须唯一，不自动挑选记录 |
| `同一个文件不能同时填写 url 和 file` | `url` / `urlKey` / `file` 的互斥组合写错；json / yaml 主包允许 `urlKey` + `file` |
| `source.packageVersion 不适用于当前来源和版本读取方式` | 派生规格必须与 package 版本来源搭配 |
| `source.version 不能与 source.versionFrom 同时填写` | 同一组的集中写法与分散写法混用；改为仅保留 `source.version` |
| `必须且只能声明一种摘要来源` | 同一个 checksum 同时填写多个选择字段，或 format: page 又填写了其它来源 |
| `不支持的 portableMode` | 只接受 clean / overwrite，不把拼写错误当默认清理模式 |
| `postInstallCopy[0].to 不能为空` | 复制规则缺必填目标路径；命令缺 exe 同样会明确报字段错误 |
| `detect.exe 只对 cliVersion 有效` | 别的检测方式要用 `pathGlob` |
| `软件源条目 id 不合法` | id 必须是合法的单层目录名，完整限制见[条目字段](#条目字段)。id 不能是 `.` 或 `..`，也不能以点结尾。中间有连续的点可以，例如 `one..two`。 |
| `installArgs 含有控制字符或未闭合的双引号` | 参数模板必须引号配对 |
| `软件源里的解压路径…不能包含上级目录（..）` | `extractFiles` / `stripTopDir` / `installerExe` / `postInstallCopy` 都不允许越界 |
| `压缩包缺少所需路径：…` | `stripTopDir` / `extractFiles` 写的路径在包内不存在（含通配时零命中）。先按包内实际结构核对路径 |
| `压缩包里的路径「…」命中了 N 项（…），无法确定要取哪一个` | `stripTopDir` / `extractFiles` 的通配命中多项。包内同名候选并存时必须写得更具体，或改用 `extractFiles` 逐条声明 |
