# 数据文件

## 位置总览

```
%USERPROFILE%\.winst\                    数据目录，可用 WINST_HOME 覆盖
├── winst.lock                           数据目录锁（记录占用者 PID、启动时间和运行路径）
├── config.json                          用户配置
├── lists\                               安装清单目录（按需创建）
│   └── setup.list
└── apps\                                安装包位置（pkgDir 默认值）
    ├── winst.json                       缓存索引（整个 pkgDir 一份）
    ├── winst.json.lock                  缓存索引写入锁
    ├── .winst-locks\<id>                各软件的包锁
    ├── <id>\                            各软件的主包与配套文件
    │   └── winst-download\              下载暂存目录与任务记录
    └── manifests\
        ├── sources.json                 软件源列表
        ├── local.meta.json              本地清单的 sidecar
        ├── *.json                       本地清单
        └── remote\
            ├── <用户>__<仓库>.json       远程清单缓存
            └── <用户>__<仓库>.meta.json  元数据与逐条解析锁

<installRoot>\                           软件安装根目录，默认 %USERPROFILE%\winst
├── state.json                           安装台账
├── winst\                               winst 自身（入口、LICENSE、Modules\，开发树还含 VERSION.txt）
└── <id>\                                各软件安装目录
```

- `pkgDir` 可指向 U 盘或 NAS，安装包、源列表和清单缓存随之一同共享。
  网络共享**只支持 UNC 路径**（`\\服务器\共享名\目录`），不支持映射盘符（`Z:\...`）：映射只在当前登录会话可见，winst 以管理员身份运行时往往访问不到。
  UNC 拒绝设备命名空间、空路径段、非法字符、`.` / `..` 及共享名或子路径段的尾点、尾空格；规范化失败会报错。共享名可带 `$`。配置、环境变量与命令行中的 UNC 路径使用相同校验。
  共享需要认证时，在「设置 → 安装包位置」里先输入 UNC 路径，再按提示单独输入账号与密码（密码不回显）。账号处回车跳过认证；填写账号后密码必填，空密码会返回账号输入。winst 先验证账号和密码，再让 Windows 保存登录信息。确认可以打开共享文件夹后，才保存它的位置。`config.json` 只记录路径。路径里不要写账号密码。
  系统错误 `1219` 表示对应服务器已有其它凭据的 SMB 会话，需手动处理该服务器的连接；winst 不清空其它共享连接。验证后临时 `IPC$` 会话清理失败时显示残留警告，即使凭据随后保存成功也保留该警告。
- `installRoot` 只允许本地路径，拒绝 UNC 和网络映射盘；配置、环境变量和命令行覆盖都遵循此限制，只有 `pkgDir` 可以使用 UNC 共享。更改 `installRoot` 只对此后的安装生效：已装软件留在旧位置继续可用，改完会列出旧位置里已有的软件目录。安装记录跟着安装位置存放，新位置暂时是空的。
- 新位置没有台账时，`winst repair` 会扫描安装目录、注册表和 Appx 记录来重建。`winst list --cached` 与部分菜单页面也会[自动校对台账和索引](install-flows.md#修复repair)。
- winst 写出的 JSON、`.list` 和生成的文本文件使用 UTF-8 无 BOM。`Write-FileAtomic` 检查目标路径链后先写临时文件，再进行原子替换；替换失败保留原文件并明确失败，不退化为直接覆盖。写入或替换失败同样会清理临时文件；共享目录「可写不可删」或临时文件被其它进程占用导致删不掉时，`--verbose` 会给出路径（清理失败不影响写入结果，也不掩盖原始错误）。
- 入口同时持有数据目录的 `winst.lock` 与 Temp 下的 `.winst-stage.lock`，分别防止数据并发写入和固定暂存目录冲突。暂存锁位于 `.winst-stage` 旁，两个句柄都在业务及暂存清理结束后释放。锁文件保留供下一次启动复用。占用状态由句柄决定，进程被强制终止时由系统释放句柄。只读的版本/帮助调用不抢锁。

## config.json

| 键 | 类型 | 默认值 | 说明 |
|---|---|---|---|
| `installRoot` | string | `%USERPROFILE%\winst` | 本地软件安装根目录与台账位置，拒绝 UNC 和网络映射盘；环境变量/PATH 的作用域由实际安装目录是否位于 `%USERPROFILE%` 下决定 |
| `pkgDir` | string | `<数据目录>\apps` | 安装包与清单数据位置 |
| `pruneOldPackages` | bool | `true` | 本次下载了文件或成功恢复了下载任务时，全部文件登记成功后清理同 id 目录中不再需要的旧包 |
| `manifestTTLHours` | int | `24` | 软件源及逐条版本信息的缓存有效期（小时）；不大于 0 时逐条信息视为总过期 |
| `proxy` | string | 空 | 代理地址 |
| `fluxdownApi` | string | `""` | FluxDown 本机管理服务的 HTTP(S) 根地址，可使用回环 IP 或 localhost。留空时，可以沿用 FluxDown 里设置的地址。如果环境变量和 FluxDown 里都没设置地址，就使用 `http://127.0.0.1:17800`。 |
| `fluxdownToken` | string | 空 | Windows 当前用户的 DPAPI 密文。通过设置菜单或 `winst config set fluxdownToken` 隐藏输入，查询时仅显示「已设置」或「未设置」 |
| `proxyMode` | string | `auto` | `auto` 系统默认连接失败再试配置的代理；`always` 使用配置的代理；`off` 只用系统默认连接（可能使用系统代理/PAC）；`download-direct` 下载先用系统默认连接、失败再用配置的代理，其它请求用配置的代理。当次显式传入非空 `--proxy` 时覆盖代理地址，且 `off` 按 `always` 处理。未配置代理地址时均使用系统默认连接 |
| `updateFilesOnly` | bool | `true` | 更新已登记软件时只替换文件，不改环境变量和 PATH；已存在的快捷方式仍会校验并修正指向错误 |

- 路径支持 `%VAR%`，写入时保留原文，读取时展开；相对路径以数据目录为基准归一化。
- 布尔项接受 `开` / `关`、`on` / `off`、`true` / `false`、`yes` / `no`、`y` / `n`、`1` / `0`；无法识别的配置值不会被当作明确的 false。
- 缺少配置文件时使用默认值，缺键时只补相应默认值。JSON 无法解析、根结构错误或已知键的值类型错误时，winst 尝试将原文件备份为 `config.json.bak`，提示备份结果并整份改用默认配置。读取和保存都只处理表中列出的键，`fluxdownApi` 与 `fluxdownToken` 仅在显式设置了值时写入。
- GitHub 通过网页通道访问，不需要令牌。
- FluxDown 地址和 Token 分别按环境变量（`FLUXDOWN_URL`、`FLUXDOWN_TOKEN`）、winst 显式配置、`%APPDATA%\zerx\fluxdown\config\cli.toml`、默认值的顺序取用。清除 winst 的显式值后按此顺序重新取值。需要从 `cli.toml` 取值时，字段格式错误会使服务探测失败，诊断给出行号和字段名，Token 值始终隐藏。

**路径解析优先级**

```
pkgDir      : --pkg-dir > WINST_PKG_DIR > 脚本同目录已存在的 apps\ > 有效 config.json > <数据目录>\apps
installRoot : --install-root > WINST_INSTALL_ROOT > 有效 config.json > %USERPROFILE%\winst
```

首次设置和后续修改都会先用待保存的配置解析生效路径，写入成功后菜单才显示新的路径和来源。手动恢复默认文件夹时，请删除对应的设置项。如果把 `pkgDir` 或 `installRoot` 写成 `""`，这次运行会对所有设置使用默认值。脚本同目录存在 `apps\` 即优先作为包目录，这正是离线套装的零配置入口；可用参数或环境变量显式覆盖。

## state.json（安装台账）

位置 `<installRoot>\state.json`。

```json
{
  "schemaVersion": 2,
  "installed": {
    "jdk21": {
      "version": "21.0.5+11",
      "type": "portable",
      "group": "JDK",
      "installDir": "D:\\Apps\\jdk21",
      "installedAt": "2026-09-07T10:00:00",
      "updatedAt": "2026-09-07T10:00:00",
      "manifestOrigin": "dsx42/winst-manifest",
      "managed": "winst",
      "appliedEnv": [ { "name": "JAVA_HOME", "scope": "Machine", "existed": true, "previous": "D:\\LegacyJdk" } ],
      "appliedPath": [ { "path": "D:\\Apps\\jdk21\\bin", "scope": "Machine" } ],
      "appliedShortcuts": [],
      "appliedShortcutHashes": {},
      "appliedFiles": [],
      "appliedFileVersions": {},
      "appliedFileRules": {},
      "oldVersions": [],
      "uninstall": {
        "method": "portable-dir",
        "removeEnv": [ "JAVA_HOME" ],
        "removePaths": [ "{installDir}\\bin" ],
        "commands": [],
        "uninstallArgs": "",
        "nameRule": "",
        "shortcutName": ""
      }
    }
  }
}
```

要点：

- `schemaVersion` 当前为 `2`。读取时一律归一化（与 `schemaVersion` 取值无关）：字符串形式的 `appliedEnv` / `appliedPath` 转为带 `scope` 的对象，字符串项按 `User` 处理；需要保存时由后续流程落盘。高于当前版本则拒绝继续，提示升级 winst。
- JSON 无法解析或未读到根对象时，先备份为 `state.json.bak-<日期和时间>-<8个随机字符>`，再在内存中重建空台账。备份失败会返回错误并停止写入，避免覆盖唯一副本；成功备份后的重建由后续保存落盘。 `installed` 可缺省或为 `null`。若它的结构不是对象或其中有无效条目，读取层会报错并阻止写回，保留原文件。
- `installedAt` 是首次登记时间，`updatedAt` 是最近一次通过条目级接口写入该记录的时间。修复扫描的整份合并保存不经过该接口，不会统一重写这两个时间戳。
- `appliedEnv` 用 `name` 和 `scope` 标识变量，`existed` 和 `previous` 保存首次接管前的存在状态与原值。`appliedEnv` 和 `appliedPath` 只登记实际写入项，`repair` 新扫描的条目不从清单推导归属。缺少原值时的处理及共享项移交见[卸载流程](install-flows.md#卸载)。
- `appliedFileVersions` 保存实际落位附件的元数据快照，包括版本、ETag、修改时间、大小、校验摘要、`compare` 和落位所用包的实测 `sha256`。附件落位成功后提交快照，失败时保留此前的记录。
- `appliedFiles` 记录附件落位路径。`appliedFileRules` 是文件名到落位规则 JSON 文本的内部字典，含 `dest`、`extract`、`stripTopDir`，用于判断[是否重新落位](install-flows.md#2-主包与配套文件落位)。`managed` 为 `winst` 或 `external`。外部登记的实际写入项为空，卸载程序仍可按当前清单定位。
- `uninstall` 保存安装时的卸载操作；源条目删除或修改后，已登记软件仍可使用快照。`nameRule` 可以是字符串或字符串数组。
- 卸载及共享系统项判断只读取 `manifestOrigin` 对应来源的解析锁；来源未知、已移除或该来源没有可用计划时只使用台账快照，不采用其它同 id 来源的定义。
- `appliedShortcutHashes` 由 winst 写入，保存 `appliedShortcuts` 对应路径的 SHA256。创建或修正快捷方式时记录摘要，共享链接须经其他条目的登记与当前摘要确认。卸载按登记路径处理，无须比对摘要，详见[共享链接的清理](install-flows.md#卸载)。
- `oldVersions` 记录与当前版本并存的同产品低版本，结构为 `{ version; detail; recordKey }`；`recordKey` 使用 `Registry32::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\<键名>` 或 `Registry64::...` 标识视图，用户级记录的根为 `HKEY_CURRENT_USER`。回读与删除使用同一视图；兼容旧提供程序路径，其中 `WOW6432Node` 指向 32 位视图，其余路径在 64 位系统指向 64 位视图。卸载入口选择与各检测方式的行为见 [安装流程](install-flows.md#版本检测)。有效检测命中时更新并清退消失版本，检测未完成或版本未知时保留已有记录。
- `installed` 的 id 使用 Ordinal 比较；写入拒绝仅大小写不同的冲突身份，避免共享 Windows 目录或产生不可解析的 JSON 属性。
- `download` 类型不写安装台账。

### 条目级写入与读缓存

安装、更新、引擎和 winst 自身记录、外部登记都通过 `Save-WinstInstalledAppEntry`：重读最新台账，只覆盖目标 id，沿用已有 `installedAt`，写入当前 `updatedAt`，最后整份原子落盘。这样可避免安装流程开始时的旧快照覆盖嵌套引擎或自更新流程刚写入的记录。卸载时先读最新的安装记录，只删掉当前软件。修复时把扫描结果合并到安装记录中再保存。

`Read-WinstState` 按路径和文件戳（最后写入时间、长度）缓存解析并归一化后的台账：

- 命中文件戳时，`Copy-WinstState` 返回新的外层字典。默认逐条复制，条目内数组及 `uninstall` 等嵌套对象按引用共享。指定 `-ForEntryReplacement` 时整个条目按引用共享。
- 因而不是深拷贝：写台账要整条替换（`Set-WinstInstalledApp`），不能就地修改 `appliedEnv` 或 `uninstall` 的元素，否则会污染缓存。
- `Save-WinstState` 落盘后先失效相关系统缓存，再用刚写入的内容和新文件戳刷新台账缓存，因此随后读取能看到已落盘内容；外部改动通过文件戳失效。

## winst.json（缓存索引）

位置 `<pkgDir>\winst.json`，与各 id 目录同级。

```json
{
  "jdk21": {
    "version": "21.0.5+11",
    "files": [ "jdk21.zip" ],
    "hashes": { "jdk21.zip": "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824" },
    "manifestHashes": {},
    "downloadedAt": "2026-09-07T09:00:00",
    "fileMeta": {
      "jdk21.zip": {
        "url": "https://github.com/example/packages/releases/download/jdk-21.0.5%2B11/jdk21.zip",
        "manifestOrigin": "dsx42/winst-manifest",
        "sourceVersion": "jdk-21.0.5+11",
        "etag": "\"9a1f3c\"",
        "lastModified": "Wed, 02 Sep 2026 03:11:07 GMT",
        "size": 182340000,
        "downloadedAt": "2026-09-07T09:00:00",
        "lastCheckedAt": "2026-09-07T09:00:00",
        "expectedHash": "",
        "expectedAlgorithm": "",
        "checksumHashFile": "",
        "checksumHashFrom": "",
        "checksumFingerprint": ""
      }
    }
  }
}
```

- `hashes` 保存各文件从本地安装包计算得到的 sha256；`manifestHashes` 保存本地安装包按软件源声明算法计算得到的摘要（非 SHA256 时单独记录，例如 `{"jdk21.zip": {"sha512": "<摘要>"}}`）。这两项是本地实测值，远端期望值另存于 `fileMeta.expectedHash`；新下载的包必须实算并比对，通过后同时写入索引。
- `version` 是已缓存主包的版本。下载并校验新主包时，按清单登记本次远端版本，或从主包、指定附件读取一次软件版本。登记值已应用 `source.version.rewrite`。以后复用主包直接使用此值，刷新软件源、改变取版规则或单独更新附件均保留它。
- 旧条目缺少 `version` 时，安装、下载或制作套件需要版本且清单支持包内取版，winst 会补读并写回。只能从远端取版的旧包显示「缓存版本未知」，下次下载主包时登记。手工替换文件时请同步更新或清除该文件的登记；替换主包还需更新或清空 `version`。
- 条目级 `downloadedAt` 记录主包下载时间。主包缺少文件级下载时间时沿用已有条目时间。每个附件在自己的 `fileMeta` 中记录下载时间。

### 下载任务与恢复

- 新任务在 `<pkgDir>\<id>\winst-download\<workId>\` 中下载。每个软件共用一份 `winst-download\.tasks\<id>.json`，其中 `files` 按文件名分别保存主包和附件的任务。桌面服务接单前记录下载目录、来源、版本和预期摘要，接单后补写任务 ID；创建响应丢失时按工作目录找回。独立 CLI 和 HTTP 引导下载在文件校验通过后写入完成记录。`workId` 标识工作目录，`taskId` 标识服务任务。`urlFingerprint` 用于比较地址，`request` 用于比较代理、Cookie、Referer 和 User-Agent。
- 手动粘贴模式的主包在缓存索引的 `fileMeta` 和下载任务记录里保留 `thenPasteUrl: true`。索引的 `url` 保存中转页，任务的 `urlFingerprint` 对应该页。没有预期摘要时，服务任务另外用 `transferFingerprint` 检查直链是否改变。未带标记的旧记录仍按原下载地址处理。
- `WinstDownloadBatch` 仅存于内存。临时直链按缓存根目录、区分大小写的软件 id、来源、包版本、文件版本、文件名、中转页和预期摘要匹配。预检大小、代理、User-Agent 和重试计数仅在批次内有效。同一文件身份共用输入和重试额度，最后一次传输或传输失败后清除直链。正常结束、取消或异常退出均清理批次。
- 同一缓存根目录下，任务按区分大小写的 id 和忽略大小写的文件名定位。不同文件身份共用位置时，须在包锁内核对任务、来源与摘要。当前文件登记成功且原任务清理完成后，后续会话才按无原任务处理。清理失败或外部任务变化时保留现场并报错。传输顺序见[批次流程](install-flows.md#需要粘贴直链的主包)。
- 标有 `rejected: true` 的任务不能恢复。仅检查、正式恢复和离线操作均在读取声明摘要或查询服务前拒绝该任务。服务报告完成也不能将其发布到缓存。摘要不符后的自动重试沿用当前批次的直链，重建任务并使用新的工作目录。跨批次重新下载时，按需重新收集直链。
- 临时直链不写入计划、解析锁、索引或任务记录，错误和详细日志不重复显示直链。终端及外部程序的记录风险见[粘贴直链](cli.md#在终端粘贴下载直链)。
- 恢复按文件名单独保存的服务记录时，winst 先合并记录，再连接原服务核对任务。若同名记录指向同一工作目录，且服务、计算机、磁力标志、手动粘贴标志、文件版本和摘要一致，从单文件记录补齐汇总条目缺少的任务 ID、请求指纹、地址指纹和直链指纹。非空标识或指纹冲突时保留两份记录并报错。若单文件记录没有 `workId` 而汇总条目已指定独占目录，使用汇总条目。合并结果写入成功后清理单文件记录。服务任务的 `workId` 缺失、为 `null` 或空字符串时沿用原路径。普通下载位于 `winst-download\`，磁力下载位于 `winst-download\.local\<文件名>\partial\`。来源名或版本字段中的 `null` 和空字符串视为相同值，来源或版本有变化时重新下载。普通服务任务缺少来源名或包版本字段时，通过身份核对后补记，并沿用原任务 ID。手动粘贴任务缺少来源名、包版本或文件版本字段时须重建。
- 校验成功后记录实际文件名 `actualName` 和实测 SHA-256 `verified`，再将文件移动到 `<pkgDir>\<id>\<文件名>` 并更新 `winst.json`。恢复时重新计算摘要并核对 `verified`。离线时不查询桌面服务，尚无 `verified` 的服务任务需要可核对的来源摘要才能确认下载完成。登记完成后清理该文件的任务记录和工作目录。移动失败可重试移动；移动后登记失败则重新核对正式文件并补登记。FluxDown 桌面保留完成历史。
- 重建服务任务时，已停止的旧任务文件转存到 `.tasks\replaced\`，待该软件所有文件登记成功后清理。独立 CLI 与 HTTP 引导下载的失败副本保存在 `.local\<文件名>\failed\`，下一次实际下载同名文件前会清除。打开缓存详情且没有任务记录时，会清理未绑定任务的空工作目录，即使首次下载还没有登记文件。已有正式缓存时，也会清除与已登记文件内容相同的闲置副本。没有正式副本、也无法核实写入状态时，保留非空工作目录。确认下载进程已停止且可以丢弃该软件的全部缓存后，可执行 `winst clean <id>`。汇总记录和带有原服务地址、计算机名的旧记录会阻止整包清理，包括文件名恰好带临时后缀的完整旧记录。半写的原子临时文件、仅含汇总数据的临时副本和 `replaced` 子目录可随包清除。

### 文件元数据与索引维护

- `fileMeta` 记录下载或按当前源摘要验证的来源名（`manifestOrigin`）、文件地址或中转页地址、文件自身版本（`sourceVersion`）、HTTP 校验器（`etag` / `lastModified`）、大小、下载与检查时间，以及 `expectedHash`（远端期望摘要）、`expectedAlgorithm`（摘要算法）和校验文件声明。读取已有文件记录时使用登记的来源名。`manifestOrigin` 缺失或为空白时按官方源 `dsx42/winst-manifest` 处理。文件在 `fileMeta` 中没有记录时，来源仍未知。`sourceVersion` 只在这个文件有自己的版本时才有值：从包内取版的主包写空；配套文件仅当声明 `files[].versionListUrl` 并独立解析出版本时记录。它同时用于新鲜度判断、声明变更检测和离线校验；切换 `hash` / `hashFile` 时来源字段必须成组更新。
- 声明指纹包含本地文件名、文件地址（手动粘贴时为中转页）、文件自身版本、`hashFile` 地址和 `hashFrom` 规则。配套文件只使用自身版本。同一来源的指纹匹配时，在线和离线均可复用已保存的期望摘要。缺少匹配值需联网补取，离线报错。已登记文件仍存在时按算法复用实测摘要，缺少相应算法的记录才计算并写回。摘要不符时在线重取，离线保留文件并报错。
- 联网核验时，`compare` 含 `checksum`、需要确认当前来源或制作完整套件时会重新请求校验文件。新下载使用本次取得的校验值。提取摘要时优先匹配 `sourceFileName`，未指定时使用本地文件名。未声明摘要的包按[新鲜度规则](install-flows.md#缓存与新鲜度)判断。
- 索引在进程内按文件戳缓存，命中后仍检查目录是否存在。`Save-WinstCacheIndex -Update` 在持有包目录下的 `winst.json.lock` 时重新读取索引，再执行修改块；修改块只改本次涉及的条目，不回写旧快照。字段与值相同时不重写索引，数据变化时经 `Write-FileAtomic` 原子写入并失效 JSON 缓存。安装、清理、修复和套件制作共用此入口。
- 整份索引缺失或损坏时按目录中的文件名重建，版本、摘要和下载时间留空；根必须是对象，数组和标量按损坏处理。损坏文件先安全备份为 `winst.json.bak`，原文件和备份路径均不得经过重解析点。已有备份与原文件摘要一致时直接复用，重新复制后须核对备份摘要。备份失败时可以展示内存重建结果，但禁止写回索引。单条记录无法归一化时只重建该条且不立即整份回写，避免误伤原文中的其它记录。非法 id 或占用 `manifests`、`.winst-locks` 等保留目录名的记录会被跳过，并禁止覆盖原索引。
- 索引中目录已不存在的条目会从内存结果剔除，`Changed` 为真时由修复或后续写入落盘。`winst repair` 会校对并保存必要的索引修复，但不删除安装包。
- `<pkgDir>\.winst-locks\<id>` 按软件包协调规划、发布、记账、安装读取、套件复制和清理。本地与 UNC 使用相同规则。`winst.json.lock` 协调索引读改写。同一个锁等待最多 10 秒，超时或权限错误会报告，进程结束后系统释放句柄，锁文件保留。软件源刷新有各自的流程。

## 清单文件（.list）

安装清单是 UTF-8 行式文本。清单目录优先使用脚本同目录下已有的 `lists\`，否则使用 `<数据目录>\lists\`；默认文件名为 `setup.list`。

```text
# 重装系统后要装的软件
jdk21
idea
vscode==1.96.0
```

- 空行忽略，`#` 开头为注释；保存时注释集中写在文件开头，随后按条目顺序写回，不能保留原始行位置。
- 每行是 `id` 或 `id==版本`；行尾没有单独的注释语法，示例中的注释必须独立成行。同一 id 只保留第一次出现，比较区分大小写；非法 id 行记为坏行，保存时会丢弃，调用方负责提示。
- 编辑清单时保存用户选择的条目。制作套件时，目标清单还包含引擎、winst 和传递依赖。
- `id==版本` 用于声明期望版本；联网时与明确的源版本比较，离线 `bundle install` 与实际缓存包版本比较。版本不一致或待确认时会提示，菜单可选择继续或跳过，CLI 继续执行可用计划。
- 通过清单管理功能输入的显式路径也必须位于当前清单目录下，并统一使用 `.list` 后缀，防止任意路径写入。

## manifests/sources.json

```json
{
  "_version": 1,
  "sources": [
    { "repo": "dsx42/winst-manifest", "url": "https://raw.githubusercontent.com/dsx42/winst-manifest/main/manifest.json" },
    { "repo": "owner/repo", "url": "https://raw.githubusercontent.com/owner/repo/HEAD/manifest.json" }
  ]
}
```

读取时也接受每项的 `name` 作为 `repo`，或直接用数组作为源列表；写出统一为上述结构。本地源 `local` 不记录在此。

仅文件缺失视为空列表；空正文、非法 JSON、错误结构或无法读取时明确报错，停止源列表写入并保留原文件。空源列表可写为 `[]` 或含空 `sources` 数组的对象。

`Ensure-OfficialManifest` 将[内置源](manifest.md#软件源) `dsx42/winst-manifest` 保持在首位，缺失时自动补齐，地址偏离时纠正。

## manifests/remote/*.meta.json（sidecar 与解析锁）

```json
{
  "url": "https://raw.githubusercontent.com/dsx42/winst-manifest/main/manifest.json",
  "version": "2026.10.20",
  "fetchedAt": "2026-10-20T16:49:00",
  "resolvedAt": "2026-10-20T08:49:12.0000000Z",
  "apps": []
}
```

`apps` 数组按软件保存解析后的安装计划。下面以一个主包为例，文件名、地址及版本与上面的缓存索引示例对应。

```json
{
  "id": "jdk21",
  "name": "Eclipse Temurin JDK 21",
  "description": "Java 开发工具包",
  "type": "portable",
  "version": "21.0.5+11",
  "group": "JDK",
  "dependencies": [],
  "processes": [],
  "manifestOrigin": "dsx42/winst-manifest",
  "resolvedAt": "2026-10-20T08:49:12.0000000Z",
  "versionObservation": { "version": "21.0.5+11", "firstSeenAt": "2026-09-07T01:00:00.0000000Z" },
  "sourceVersion": "jdk-21.0.5+11",
  "sourceVersionRewrite": [ { "pattern": "^jdk-", "replace": "" } ],
  "ok": true,
  "error": "",
  "notes": [ "版本号已统一写作 21.0.5+11（软件源里是 jdk-21.0.5+11）" ],
  "download": {
    "kind": "github",
    "repo": "example/packages",
    "tag": "jdk-21.0.5+11",
    "files": [ {
      "url": "https://github.com/example/packages/releases/download/jdk-21.0.5%2B11/jdk21.zip",
      "name": "jdk21.zip", "dest": "", "hash": "", "hashFile": "", "hashFrom": "",
      "version": "jdk-21.0.5+11", "versionOwned": true, "compare": "auto"
    } ]
  },
  "install": { "method": "portable", "stripTopDir": true, "portableMode": "clean", "keep": [], "extractFiles": [], "mainExe": "bin\\java.exe" },
  "postInstallCopy": [],
  "env": { "JAVA_HOME": "{installDir}" },
  "addToPath": [ "{installDir}\\bin" ],
  "shortcuts": { "desktop": false, "startMenu": false },
  "postInstall": [],
  "detect": { "method": "fileversion", "pathGlob": "{installDir}\\bin\\java.exe" },
  "uninstall": { "method": "portable-dir", "removeEnv": [ "JAVA_HOME" ], "removePaths": [ "{installDir}\\bin" ] }
}
```

- sidecar 的所有字段与磁盘记录相同时不写盘，保留文件内容、修改时间及汇总缓存；对象键顺序或 JSON 排版差异不触发写入。真实刷新产生的新时间戳属于记录变化，仍需保存，以维持共享缓存的有效期判断。
- `resolvedAt` 使用带时区的 UTC 格式；读取兼容没有时区的本地时间文本。
- 顶层 `fetchedAt` 是本次取得或复用清单的时间，每次成功刷新都会改写；顶层 `resolvedAt` 是本次 sidecar 写入时间。每条 `resolvedAt` 用于 `manifestTTLHours` 的按需刷新判断，保留上次成功结果时也会更新为本次尝试时间。
- `versionObservation` 按软件源和区分大小写的 id 保存最近一次明确取得的源版本 `version` 及其首次获取时间 `firstSeenAt`（UTC）。按 `source.versionRewrite` 改写后的完整版本文本比较，构建号改变或版本回退也重新计时。只有首次成功取版或版本变化时才写新时间。旧缓存从下次成功取版开始记录。
- 解析失败、未知版本、包内取版、缓存取版和本次未解析的条目保留已有观测记录，不用它回填当前版本。安装、下载及仅更新附件不会改变首次获取时间。清退条目或删除解析锁会清除对应记录。该时间只反映这份缓存的观测情况，不能推断上游发布时间。
- `download.files[0].thenPasteUrl` 为 `true` 时，`url` 是中转页，`pageUrl` 是列表页，`sourceFileName` 是用于比对文件和提取摘要的源文件名，`name` 是本地保存名。中转页的响应长度、ETag 和修改时间不会用作主包的远端信息。
- 来源版本按 `sourceVersionRewrite` 中的规则改写后写入 `version`，发生改写时 `sourceVersion` 保留上游值。`download.files[]` 中的 `versionOwned` 表示文件有独立版本，只有为真时才将该文件的 `version` 记入索引的 `fileMeta.sourceVersion`。
- `versionFromPackage: true` 表示需要从包内取版。解析时若从 `winst.json` 读到版本，会在计划中标记 `versionFromCache: true`。该版本不参与跨来源远端最高版本或联网安装清单的固定版本比较。离线套件安装按所选来源的缓存包比较固定版本。
- `remoteFresh` 记录包内取版条目的主包比对结果，取 `changed`、`unchanged` 或 `unknown`。只有结果为 `unchanged`、索引中的主包仍存在且其 SHA-256 与 `remoteFreshHash` 一致时，列表和更新检查才采用当前索引的版本。
- 包内取版的主包下载并登记成功，或在线复用网页点击取得的主包并重新核验通过后，winst 在同一把 `.lock` 锁内重读解析锁，更新下载信息、`remoteFresh` 和 `remoteFreshHash`。已被新解析结果替换的条目保持不变。新读出的包版本写入 `winst.json`，这一步不改解析锁的 `version` 或 `versionFromCache`。
- `portable` 条目的 `restoreOnUpdate` 在解析锁中只保存查询命令、恢复命令和策略。更新前采集到的软件包列表仅保留在本次操作的内存中。
- 按需刷新只解析指定 id，未解析过的条目不写入 `apps`，已从清单删除的 id 会清退。失败条目可含 `ok: false` 和 `error`，或在沿用的计划上记录 `lastResolveError`。补解析及沿用条件见[源刷新与解析锁](manifest.md#源刷新与解析锁)。
- 刷新解析成功但持久化失败时，本会话保留最新解析结果供搜索 / 安装使用，提示尚未写盘；后续成功写入会清除此会话覆盖。退出进程后只能使用磁盘上已有的数据。
- 远程清单正文与 sidecar 分开：正文缓存用于离线回退，sidecar 保存 URL、时间和解析锁。sidecar 缺失或损坏时返回空结果，不删除正文缓存。
- 本地清单没有 `remote\` 正文缓存，解析锁写入 `<pkgDir>\manifests\local.meta.json`。本地文件按[软件源优先级](manifest.md#软件源)合并，任一正文解析失败则本地源整体失败。

## U 盘离线套装

`winst bundle pack <清单> <目标目录> [--skip-missing]` 生成的结构：

```
E:\winst-kit\
├── winst.cmd                 双击启动器（进入交互菜单）
├── winst.ps1
├── LICENSE
├── Modules\                  当前运行副本的模块目录
├── manifest.json             脚本同目录存在时复制
├── manifests\                脚本同目录存在时复制
├── apps\                     安装包 + winst.json + manifests\
└── lists\                    本次生成的安装清单，以前打包的清单也会保留
```

- 收包顺序与写入目标套件的 `.list` 一致。前三项依次是 `7-Zip-CLI`、`FluxDown-CLI`、`winst`。其余软件先列传递依赖，再列依赖它的软件；每个 id 只出现一次，保留清单里的固定版本与无关软件的相对顺序。
- 制作完整套件时，补包后重读缓存索引，核对计划要求的主包、附件和声明摘要，全部通过才复制。套件索引使用实际选中的主包版本，无法确认时留空，不能套用同目录其他包的版本。`--dry-run` 只预览本地缓存。冲突、缺包与离线限制见 [`bundle pack`](cli.md#bundle)。
- `apps\manifests\` 复制源列表、远程缓存和 sidecar；脚本同目录的本地清单另外复制。索引保留目标已有的无关条目，并从来源缓存复制实际入套件的文件摘要与 `fileMeta`。打包时，`bundleSource` 记录选定的来源。更新缓存索引时，已有的 `bundleSource` 随主包 `fileMeta.manifestOrigin` 的有效值同步。从新来源下载主包，或用新来源声明的摘要确认现有主包，都能完成换源。仅更新附件且主包来源未变时，套件继续使用原主包来源。离线批量安装时本体和传递依赖各用自己的登记来源。旧套件可沿用索引首个包文件的 `fileMeta.manifestOrigin`。
- 同版本按文件摘要比较，双方均有登记摘要时直接比较索引。目标文件存在且摘要相同才跳过，十六进制字母大小写不影响比较。版本不同、缺少版本记录或索引含有用不到的旧文件时，先安全清理该 id 的旧目录再复制。只处理本次涉及的 id 目录。
- `winst.cmd` 由打包流程生成，模块和本地清单来自当前运行副本。目标机通过启动器或直接运行脚本时，若未指定 `--pkg-dir` 且 `WINST_PKG_DIR` 为空或未设置，winst 优先使用脚本同目录的 `apps\` 作为包目录。菜单读取、编辑和新建清单均使用随包的 `lists\`，配置与安装台账仍使用各自的数据目录。在目标机运行 `winst.cmd bundle install <清单名> --offline` 可按套件来源与本地包版本安装。主包版本与解析锁不同时，winst 可用同来源清单按缓存版本重新展开安装、检测和卸载步骤。只有解析锁的旧套件，如果能确认执行步骤与默认的单文件落位或直接运行主包一致，也能安装。无法匹配计划时会报告缓存版本和解析锁版本。使用 `setup.list` 时可省略清单名。

套件重复制作时整棵替换 `Modules`，避免残留旧模块或形成 `Modules\Modules`。任何待复制安装包失败都会使打包命令返回失败；已经复制的内容会保留，可修复原因后重试。
