# 架构

## 设计目标

| 目标 | 落地方式 |
|---|---|
| 单实例运行 | 共用数据目录或 Temp 的业务实例互斥，下载、解压和安装可调用外部服务或子进程 |
| 逻辑与数据分离 | 软件目录来自远程和本地清单。`install winst --from` 直接使用本地包，`New-WinstSelfPlan` 提供自身登记与快捷方式所需的信息 |
| 绿色免安装 | 入口按绝对路径 `Import-Module`，不依赖 `PSModulePath` |
| 启动快 | release 合并为单一模块，只需一次 `Import-Module` |
| 边界清晰 | 依赖单向：`Core` 在最底层，`App` 在最上层 |
| 可替换实现 | 跨模块状态、持久化、HTTP 封装在模块函数后 |

## 两种模块形态

同一份代码有两种磁盘布局，`winst.ps1` 自动发现 `Modules\` 下「目录名与其中清单同名」的模块：

| 形态 | 布局 | 用途 |
|---|---|---|
| 多模块 | `Modules\Winst.<名>\Winst.<名>.psd1` | 开发树逐个导入模块，首次取版时读取根目录的 [VERSION.txt](../VERSION.txt) |
| 单一模块 | `Modules\Winst\Winst.psd1` + `Winst.psm1` | `build.ps1` 合并模块并内嵌版本号，发布包只需导入一次 |

入口依次导入发现的清单。模块目录缺少同名清单或没有任何模块时会明确报错。没有额外的模块清单文件，新增、删除或重命名模块无需修改 `winst.ps1` 与 `build.ps1`。

## 分层与依赖

开发模块使用 `Winst.` 前缀，依赖从上层指向下层。入口按绝对路径导入，避免 `RequiredModules` 按名称搜索 `PSModulePath`。

### 模块职责

表中的直接依赖与各模块 `.psd1` 的头部注释对应。

| 模块 | 主要职责 | 直接依赖 |
|---|---|---|
| `Core` | 上下文与配置、路径安全、原子文件读写、摘要、JSON 与 YAML 读取、状态、清单字段校验和归一化、参数转义与进程输出捕获 | 无 |
| `Version` | 版本识别、比较、改写与占位符展开 | Core |
| `Net` | HTTP 请求、代理尝试、响应缓存、HTML 锚点解析、远程校验器与粘贴直链探测 | Core |
| `Ui` | 菜单、输入、分页、文案和下载进度渲染 | Core |
| `System` | 注册表卸载项、Appx 包、环境变量、PATH、快捷方式和运行进程 | Core、Version |
| `Manifest` | 源列表、清单缓存、本地清单识别和元数据文件 | Core、Version |
| `Browser` | Edge 无头抓页、通过 CDP 点击取址和读取页面摘要 | Core、Net |
| `Store` | 安装台账、缓存索引、文件完整性与缓存复用判断、安装清单读写 | Core、Version、Net、System |
| `Engine` | FluxDown 服务和独立 CLI 下载、任务恢复、解压与包内版本读取 | Core、Net、Store、Version |
| `Catalog` | 来源解析、计划生成、源刷新与解析锁、依赖解析、聚合视图与详情数据 | Core、Net、Browser、Version、Manifest、Store |
| `Install` | 安装决策、取包、文件与系统项、版本检测、台账写入、卸载、修复、引擎与自身更新 | Core、Ui、Version、Manifest、Store、System、Net、Engine、Catalog |
| `App` | 命令行解析与分发、菜单编排、页面装配、离线套装和退出码 | Core、Ui、Version、Manifest、Store、Install、Catalog |

`Ui` 只负责展示和输入。需要台账或软件源的页面由 `App` 或领域模块准备数据。`Install` 将 `Ui` 的 `New-WinstDownloadProgress` 生成的回调传给 `Engine`，详见[下载进度](install-flows.md#1-决策与取包)。

使用 `source.thenPasteUrl` 时，`Catalog` 将中转页写入主包计划。`App` 用 `Invoke-WinstInstallBatch` 筛选可能需要手动取址的目标，`Install` 只为这些目标提前准备任务并集中收集直链，`Net` 预检后由 `Engine` 传输。普通目标逐项检查、执行并报告结果。`App` 退出批次时清理临时直链。详见[批次流程](install-flows.md#需要粘贴直链的主包)和[下载任务与恢复](data-files.md#下载任务与恢复)。

`Net` 按协议查询默认浏览器并生成 User-Agent。`Browser` 按实际启动的 Edge 生成独立标识。`Store` 和 `Catalog` 按来源、软件和文件匹配无头会话的下载请求头。

FluxDown 管理 API 的路由和错误响应由 `Winst.Engine` 的 `Invoke-WinstFluxApi` 维护，任务编辑的 RPC 握手与兼容版本范围由 `Set-WinstFluxTaskRequest` 维护。默认回环地址及配置优先级由 `Winst.Core` 的 `Get-WinstFluxSettings` 维护，默认值见[数据文件](data-files.md#configjson)。

YAML 来源由 `Winst.Catalog` 的 `Resolve-YamlSource` 独立分派（与 `Resolve-JsonSource`、`Resolve-XmlSource` 分离），首请求、`follow` 详情请求与 `direct` / `page` 的独立 YAML 取版共用同一读取逻辑。解析器 `ConvertFrom-WinstYaml` 位于 `Winst.Core`，以纯 Windows PowerShell 5.1 脚本实现，不依赖外部模块、程序或随包 DLL，返回区分大小写的字典、保序数组及文本标量。

## 模块结构与加载

```
Modules\Winst.Store\
├── Winst.Store.psd1     元数据（版本、GUID、说明、依赖注释）
├── Winst.Store.psm1     加载器
├── Public\*.ps1         导出函数
└── Private\*.ps1        内部辅助，不导出
```

通常每个文件里放一个函数。常量和状态可以分别集中在一个文件里。

`.psm1` 通过共用的 `Modules/Import-WinstFunctionFiles.ps1` 依次点源 `Private\` 与 `Public\` 下的文件（按路径排序），再用 AST 从 `Public\` 收集函数名并 `Export-ModuleMember`。`build.ps1` 按相同顺序合并成 release 的 `Winst.psm1`，导出名单在构建期算好，同名函数会使构建失败。

- 新增函数文件无需修改加载器、入口或构建脚本；文件名与函数名按约定一致。
- 函数文件只定义函数。`WinstState.Type.ps1` 在加载时用 `Add-Type` 声明 `Winst.State` 和 `Winst.AtomicFile`，用于共享状态、有界输出捕获和原子替换。跨模块调用的函数必须放在 `Public\`。
- 被依赖函数通常到调用时才需要存在，因此按目录名排序加载不影响正确性。

## 跨模块状态与缓存一致性

PowerShell 的各模块有独立 `$script:` 作用域。`Winst.Core` 用 `Add-Type` 声明静态 `Winst.State` 字典，所有模块只通过 `Get/Set/Test/Remove-WinstState` 访问：

- `Initialize-WinstState` 必须在业务代码前执行，集中声明 CLI 选项、HTTP/JSON/目录聚合缓存、系统快照、引擎路径缓存和菜单标志；重复执行只补空项，不清空已有缓存。
- 状态只保存进程内数据，跨进程数据必须落盘（见 [data-files.md](data-files.md)）。
- `Set-WinstState` 返回存入值，调用方必须用 `$null =` 接住，避免污染函数输出流。
- `Write-FileAtomic` 在提交成功后清除对应的 JSON 缓存。写入源列表、清单元数据或缓存索引后，`Reset-WinstCatalogCache` 清除软件汇总、搜索目录和依赖索引。`Get-LocalManifestFiles` 单独缓存当前包目录对应的本地清单文件列表，增删文件后可重启 winst 重新枚举。
- 写入台账后根据文件戳刷新或移除台账读缓存，并清除注册表、Appx、环境变量与引擎路径缓存。检查运行中的软件时实时枚举进程。
- 安装过程中可能嵌套更新引擎或 winst 自身。为避免旧快照覆盖这些写入或其他机器的修改，台账和索引按条目提交。详见[台账读缓存](data-files.md#条目级写入与读缓存)与[索引维护](data-files.md#文件元数据与索引维护)。

## 文件暂存与自身更新

绿色软件、引擎和 winst 自身共用 Temp 下的 `.winst-stage`。`Move-WinstStagedInstall` 合并保留项、替换旧目录并管理恢复标记，详见[主包与配套文件落位](install-flows.md#2-主包与配套文件落位)。

`Install-WinstSelf` 处理 `--from` 和自动安装、更新，显式执行 `winst update winst` 则走普通安装流程。两者的校验和保留规则见[自身安装与更新](install-flows.md#winst-自身的安装与更新)。当前进程继续使用已加载的模块，新代码在下次启动生效。

## 入口

仓库和发布包的 `winst.cmd` 无参数时另开窗口启动菜单并立即返回，带参数时等待 `powershell.exe` 结束并转发退出码。`bundle pack` 单独生成套装启动器，直接调用同目录的 `winst.ps1`。

`winst.ps1` 按以下顺序启动应用。

1. 设置 `Set-StrictMode -Version 2`、`$ErrorActionPreference = 'Stop'` 与静默进度。
2. 记录脚本根目录，尝试启用 TLS 1.2，并将 Windows PowerShell 的系统模块目录移到进程 `PSModulePath` 首位。按绝对路径导入本地模块并初始化状态。`WINST_DEV=1` 时强制重新导入。
3. 解析 CLI 参数并判断提权。帮助、版本查询或 `WINST_NO_ELEVATE=1` 跳过提权。需要提权时，菜单交给新窗口后原进程退出，带命令时原进程等待并转发退出码。提权失败退出 `1`。
4. `Invoke-WinstApplication` 记录脚本位置。除帮助、版本查询或 `WINST_NO_LOCK=1` 外，依次申请数据目录和 Temp 的[实例锁](cli.md#单进程限制)。命令或菜单结束后释放锁句柄。
5. 将结果映射为进程退出码；未捕获异常写 stderr 并退出 1。

入口刻意不使用 `param()` / `CmdletBinding()`，长开关一律从 `$args` 读取；同时拒绝点源加载，应使用 `-File` 运行。

## 代码约定

- **不做静默兜底**：来源解析、校验或必需字段失败时明确报错，不猜地址或版本。
- 批量安装、更新和卸载逐项处理并汇总结果。选中的依赖执行失败时，跳过依赖它的本体，继续处理其他目标。
- 清单提供的 id、文件名和相对路径先校验再拼接。整目录删除前检查目标及祖先路径的重解析点、受保护目录和调用方指定的目录边界。缓存清理范围取决于[是否指定 id](cli.md#clean)。
- 脚本编码、换行和引导脚本例外见[文件格式](development.md#文件格式)。
- **文档与注释**：使用中文，只描述当前实现。
- **id 比较区分大小写**：台账、缓存索引、清单合并统一用 Ordinal 字典（`New-WinstOrdinalDictionary`）。
