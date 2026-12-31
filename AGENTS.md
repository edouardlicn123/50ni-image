# AGENTS.md —— 50ni-image 协作 / AI 工作指引

本文件约束所有在本仓库工作的协作者（人和 AI agent）。**动手之前先读完本文件与 `devdocs/PROGRESS.md`。**

## 0. 项目速览

- **是什么**：开源 Android 相机客户端（Flutter UI + 纯 Dart 协议层），走 Wi-Fi **PTP/IP（TCP 15740）+ Sony SDIO 扩展**。
- **V1 范围**：仅 **ILCE-7C（A7C）**；连接/配对 → LiveView → 拍照/录像 → 参数读写 → 卡内浏览与下载（JPEG/ARW/视频）。
- **当前状态**：**M1 完成**（M1-1～M1-6 全部实现并在本机 2.03 真机验证：持久 GUID 握手、`GetDeviceInfo`、`0x9209` 属性表 97 项打印、收到事件；`0x9209` 数据集含 8 字节头，真机 dump 已入库为 golden fixture；M0 余 B2 ②③④ 与 B3 抓包等用户；下一步 M2 连接体验），详见 `devdocs/PROGRESS.md`。
- **许可证**：Apache-2.0（`LICENSE` + `NOTICE`，`NOTICE` 声明与 Sony 无关）。

## 1. 先读什么（按顺序，够用即止）

1. `devdocs/PROGRESS.md` —— 现在在哪、下一步做什么、在等谁（**最先看**）
2. `devdocs/IMPLEMENTATION_PLAN.md` —— 范围、架构、里程碑与验收、工程约定
3. `devdocs/design/00-ui-stack-decision.md` —— 为什么选 **Flutter UI + 纯 Dart 协议层（方案 B）**、架构红线
4. 按任务需要：`docs/A7C_CAPABILITY.md`（A7C 能/不能做什么、待验证项）、`docs/OPEN_SOURCE_APP_PLAN.md`（路线与拍板）
5. **协议事实（先查这里）**：同级项目 `G:\git\sony-camera-protocol` —— `INDEX.md`（文档地图 + 60+ 条主题速查 + 码值速查）、`docs/` 下 12 篇按功能性质分类的文档、`docs/appendix-codes.md` 完整码表；用法与红线见 §7.3
6. 追溯原始依据时：外部只读目录 `G:\git\imedecode` 下 `docs/PTP_IP_PROTOCOL.md`（规格）、`ptpip_enums.json`（枚举数值）；Sony 官方公开 PDF 只作功能/属性语义对照，不作码值依据
7. 涉及连接体验 / 密码记忆 / 连接界面时：`devdocs/design/05-connection-experience-redesign.md`（详细开发文档：根因、累计决策、分层设计、界面规格、改动清单、测试与真机验收）；文档编号规则见 `devdocs/README.md` §1

## 2. 硬规则（不可协商）

### 2.1 clean-room 红线
- **禁止**把反编译产物带入本仓库：`/home/edo/imedecode/` 下的 `decompiled/`、`decompiled_badcode/`、`smali_patches/`、`extracted/`、`*.apk`、`libpmmtp.so` 等一律不复制、不改写、不翻译进本仓库（含测试数据、注释、变量名）。
- **禁止**使用 Sony 商标/图标、`DeveloperID`（UUID）、`getTp` 常量、APK 签名证书/私钥、`libpmmtp.so`。
- 协议实现只依据**协议事实**（数值、字段布局、时序），来源限于：外部报告中的规格部分、公开资料、**用户实机抓包**。新增任何协议知识，必须能说出依据（写进 `devdocs/` 并注明来源）。
- 路线 D（新版 Scalar WebAPI 的 `getTp` 鉴权）依赖 IEM 的 APK 证书，**不得**以此为基础做联网功能。

### 2.2 技术边界
- `packages/protocol` **零第三方依赖**（仅 Dart SDK，不依赖 Flutter / 平台 API）；`packages/protocol_replay`、`packages/device` 同为纯 Dart。
- 依赖方向：`app → camera_platform（系统能力）`、`app → device → protocol`；`app/lib/features/` 之间不互相依赖（经 `app/lib/data` 的 repository 通信）；`protocol` 不反向依赖。
- `camera_platform`（本地 Flutter 插件，Kotlin）只做 Android 系统胶水（网络绑定、`MulticastLock`、前台 Service、MediaStore、权限、USB MTP），**不写协议逻辑**。
- UI 基座复用 `/media/edo/data/git/phonekit`（path 依赖）：只用其主题 / 通用 widgets / l10n / 权限基座；不把 50ni-image 业务写进 phonekit。
- 新增第三方依赖须：确有必要、许可证兼容 Apache-2.0、记录在 PR/提交说明里。

### 2.3 真机由人操作
- **AI 不假定能直连真机/相机**：不得声称做过真机验证，不得把「真机通过」写进状态位（最多写「待用户验证」）。
- 自动化测试必须**离线可跑**（单测 + pcap 回放）；需要真机的步骤写成清单交用户执行，结论由用户回填后 AI 再更新文档。
- 相机与抓包相关改动（opcode、属性、时序、分片）先有回放用例，再改实现。

### 2.4 隐私与脱敏
- 不入库：相机序列号、MAC（`X_MacAddress`）、真实 GUID、用户名路径、原始 pcap。
- 原始抓包放 `captures/`（`.gitignore`），仅入库 `tools/redact.py` 处理后的 JSONL fixture。
- 日志不打印 GUID 全量、不打印文件路径。
- 脱敏规则、占位值与 JSONL fixture 格式见 `tools/README.md`、`devdocs/design/01-fixture-format.md`（D13）。

## 3. 仓库结构

```
AGENTS.md            本文件
README.md            项目门面
docs/                对外文档：决策、能力评估、参考项目评估（协议规格已迁出，见 §7.3）
devdocs/             开发内部文档：IMPLEMENTATION_PLAN.md、PROGRESS.md、design/
packages/
  protocol/          纯 Dart 协议核心（packet / transaction / sdio / event / session / transport / model）
  protocol_replay/   纯 Dart：fixture 当假相机，供单测与离线调试
  device/            纯 Dart：DeviceProfile(A7cProfile) + 能力探测模型
camera_platform/     本地 Flutter 插件（Kotlin）：网络绑定、MulticastLock、前台 Service、MediaStore、权限、USB MTP
app/                 Flutter App：data（CameraRepository/下载队列/设置）、features（connect/liveview/capture/gallery/settings/diagnostics）、theme
tools/               pcap2fixture.py、redact.py 等可复用脚本
captures/            原始抓包（.gitignore，不入库）
```

> 现状：`packages/*`、`camera_platform/`、`app/` 骨架已落地（M0-6，2026-12-28）；`tools/` 抓包工具链已落地（M0-3：`redact.py` / `pcap2fixture.py` / `pcapio.py` / `ptpip.py` / `synth_capture.py` / `test_tools.py`）；回放引擎已落地（M0-4：`protocol` 的 `Transport` 接口 + `protocol_replay` 的 `Fixture`/`ReplayCamera`/`ReplayTransport`，设计见 `devdocs/design/02-replay-engine.md`）；`devdocs/capture-manual.md` 抓包手册已落地（2026-12-29）；协议规格 7 篇脱敏改写与官方资料转写已于 2026-12-31 **整体重写迁出**至 `G:\git\sony-camera-protocol`（见 §7.3），本仓库不再保留协议规格正文；`captures/` 由用户抓包时创建（gitignore）。

## 4. 文档职责与更新规则

| 文档 | 放什么 | 不放什么 | 何时改 |
|---|---|---|---|
| `devdocs/PROGRESS.md` | 里程碑状态、当前焦点、阻塞、决策记录、指标、进度流水 | 计划正文、长日志 | **每次任务完成/状态变化/会话收尾** |
| `devdocs/IMPLEMENTATION_PLAN.md` | 范围、架构、抽象、里程碑定义、验收、测试、风险、排期 | 完成百分比 | 计划性变更时（并在 PROGRESS 流水记一条） |
| `docs/*.md` | 公开的决策、能力边界、参考项目评估 | 内部类名、反编译痕迹；协议码表/规格正文（统一放 §7.3 的协议事实库） | 事实变化时 |
| `devdocs/design/` | 设计笔记、实测记录、选项对比 | —— | 按里程碑新建 |
| `docs/README.md`、`devdocs/README.md` | 目录索引 | —— | 增删文档时同步 |

- **`devdocs/` 文档编号（见 `devdocs/README.md` §1）**：该目录下所有 `.md`（含 `design/`）文件名必须以两位数字序号开头（`NN-slug.md`），同目录内按首次纳入时间递增，新增取当前最大序号 +1；目录索引 `README.md` 为例外。章节标题用数字层级序号（`## 1.` / `### 1.1`）。现存未带序号文档的重命名按 `devdocs/README.md` §1.2 对照表**日后**执行并同步全部引用；**从 2026-12-31 起新建文档一律直接带序号**，不得再出现无序号文件名。
- 状态取值固定：`未开始 / 进行中 / 阻塞 / 待验收 / 完成`；改「完成」必须有证据（提交、tag、回填链接）。
- `PROGRESS.md` §7 流水 **append-only**：不改写历史条目，更正用新条目说明。

## 5. 工作流程（每个任务的固定节奏）

1. 读 `devdocs/PROGRESS.md`，确认做的是 §2 当前焦点里的任务（或用户新指派）。
2. **先查参考项目经验，再动手设计/实现（优先于自己从零摸索）**：按 §7 / §7.1 的只读参考目录与开源项目，检索该功能是否已有实现思路、协议事实、踩坑记录与实测结论；命中则在写代码前把「来源 + 机型 + 核实状态 + 可借鉴/不可借鉴」留痕到 `devdocs/design/03-external-reference-notes.md` 或本次任务的 `PROGRESS.md` 流水；未命中也要写明「已检索 X/Y/Z，无相关经验」。查经验只借事实与思路，仍受 §2.1 / §7.1 的红线约束。
3. 若任务改变计划/范围/决策：先改 `IMPLEMENTATION_PLAN.md`（或记入 §4 决策），再动手。
4. 小步实现：先接口/测试向量，再实现，再跑离线测试。
5. **DoD（缺一不算完）**：代码 + 单测/回放用例 + 相关文档更新 +（涉及硬件行为）标注「待用户实机确认」+ 本任务「参考项目经验」的检索结论（或未命中说明）。
6. 更新 `PROGRESS.md`：勾任务、改里程碑完成度/状态、在 §7 末尾追加一条流水（结论 + 证据 + 下一步）。
7. 提交：约定式提交 `feat(scope): ...` / `fix(scope): ...` / `docs(scope): ...`，一个提交只做一件事；分支 `main` 保护，功能短分支；里程碑打 tag（`v0.1.0`=M1 … `v1.0.0`=M7）。

## 6. 工具与脚本约定

- 可复用脚本一律放 `tools/`：必须带 `--help`、参数化输入输出路径、**不写死绝对路径**；被用 ≥2 次就固化成工具。
- Python 3（本机 `python3` 3.13 可用）；工具依赖保持零或最少（标准库优先）。
- 构建/测试命令（各目录下执行）：
  - `packages/*`：`dart pub get` → `dart analyze` → `dart test`
  - `camera_platform`、`app`：`flutter pub get` → `flutter analyze` → `flutter test`
  - `app` 打包：`flutter build apk --debug`（`/media` 为 FUSE 且本机 Java 的 fd 时间戳调用受限时，构建目录放本地磁盘并用 `LD_PRELOAD` shim 绕过，见 `devdocs/PROGRESS.md` §7 / B4）
  - `tools/`：`python3 -m unittest discover -s tools`（离线；三个脚本均带 `--help`）
  - CI 只跑离线测试，**禁止在 CI 里连真机**。

## 7. 外部参考（只读，位于 `/home/edo/imedecode/`，不进本仓库）

> 该目录已与本文档同一套结构：报告在 `docs/`、进度在 `devdocs/PROGRESS.md`、总入口 `PROJECT_INDEX.md`、规则 `AGENTS.md`。下表除 `ptpip_enums.json` 在根目录外，均在 `docs/` 下。

| 文件 | 用途 |
|---|---|
| `docs/PTP_IP_PROTOCOL.md` | 主规格：握手、双连接、33 操作码 / 37 响应码 / 26 事件 / 139 属性 / 31 控制码 / 35 按钮、LiveView、PostView |
| `ptpip_enums.json`（根目录） | 76 枚举 / 1139 项精确数值 |
| `docs/CODE_DESIGN.md` / `docs/CODE_MAP.md` | 参考设计（状态机、线程模型、数据流）——**只借思路，不抄代码/命名** |
| `docs/WEBAPI_TRANSFER_MTP.md`、`docs/LIBPMMTP_TOKEN.md`、`docs/SMALI_PATCH.md` | 仅背景知识（V1 不使用 WebAPI 路线、不使用 `getTp`） |
| `PROJECT_INDEX.md`、`devdocs/PROGRESS.md` | 该分析项目自身的说明与日志（**不要与本仓库 `PROGRESS.md` 混淆**） |

UI 基座（可依赖，不是只读参考）：`/media/edo/data/git/phonekit` —— Flutter package v0.1.0（主题 / 通用 widgets / l10n / 权限基座）。

### 7.1 外部开源参考项目（公开 GitHub，只读，不进本仓库）

| 项目 | 许可 | 只取什么 |
|---|---|---|
| <https://github.com/Zephyr73/SonyCompanion> | GPL-3.0 | 协议事实与工程思路（RemoteTransfer `0x923B`–`0x923E`、LiveView 兜底解析、发现/网络绑定、媒体缓存等） |
| <https://github.com/edwardvon/a7c_custom_lut>（`src/mods/phonelink/IMPLEMENTATION.md` 等） | GPL-3.0 | A7C BLE/DLNA 行为与连接互斥的背景认知；**不做机身模组/固件补丁** |
| <https://github.com/chanhf/a7c-lut-studio> | GPL-3.0 | A7C 2.03 DLNA 64321 流程、NFC/扫码/5GHz 等连接实测 |

- **只借协议事实与思路，不拷贝任何源码/资源/注释文本**（GPL-3.0 与本项目 Apache-2.0 不兼容）。
- 评估、可借鉴项与待核实清单见 `docs/REFERENCE_PROJECTS.md`；来源与核实状态留痕见 `devdocs/design/03-external-reference-notes.md`。
- 引用其中任何事实到协议事实库（`G:\git\sony-camera-protocol`，见 §7.3）必须标注「来源 + 机型 + 核实状态」；非 A7C 实测的一律标「待实测」。

### 7.2 本机参考项目目录（Windows 工作区，§5 步骤 2 的检索入口）

> §7 / §7.1 写的是 Linux 原始路径；Windows 迁移后同级目录在 `G:\git\`，检索时用下列路径。全部**只读**，不进本仓库。

| 目录 | 对应上文 | 优先查什么 |
|---|---|---|
| `G:\git\imedecode` | §7 `/home/edo/imedecode/` | `decompiled/sources/` 官方 App 请求级事实（状态机、openSession、快门、PostView、Wi-Fi 连接）；`docs/` 规格与 `ptpip_enums.json` 数值 |
| `G:\git\SonyCompanion` | §7.1 SonyCompanion | 协议事实与工程思路（RemoteTransfer、LiveView 兜底解析、发现/网络绑定、媒体缓存） |
| `G:\git\a7c_custom_lut` | §7.1 a7c_custom_lut | A7C BLE/DLNA 行为与连接互斥的背景认知 |
| `G:\git\a7c-lut-studio` | §7.1 a7c-lut-studio | A7C 2.03 DLNA 64321 流程、NFC/扫码/5GHz 连接实测 |
| `G:\git\sevensee` | 未列入 §7.1（许可未核实） | 仅作同类实现/踩坑的**思路**检索，不引用其代码或未经核实的协议事实 |
| `G:\git\phonekit` | UI 基座（可依赖，非只读参考） | 主题 / 通用 widgets / l10n / 权限基座是否已有现成能力 |

- 建议顺序：**协议事实库 `G:\git\sony-camera-protocol`（§7.3，先查 `INDEX.md`）** → 官方 `imedecode` 请求级事实 → 开源同类实现的思路与踩坑 → 本仓库既有结论（`PROGRESS.md` §7、`design/03-external-reference-notes.md`、`docs/REFERENCE_PROJECTS.md`）→ 再决定设计。
- **找协议资料先查** `G:\git\sony-camera-protocol\INDEX.md`（主题速查直达章节锚点）与 `CODE_MAP.md`（A/B/C/D 四档来源的文件级索引、文档↔来源对照、红线）；需要完整码值看 `docs/appendix-codes.md`（139 属性码 / 33 操作码 / 31 控制码 / 26 事件码 / 37 响应码 / 15 包类型 / 22 数据类型 / 41 对象属性码，共 76 类 / 1139 项）。官方 PDF 无 `0x92xx`/`0xD2xx` 原生码表，原生码值只走 §2.1 允许来源。
- 只读检索、不复制源码/资源/注释；`sevensee` 等许可未核实的项目，不得把内容引入协议事实库或本仓库。检索结论按 §5 步骤 2 留痕。

### 7.3 协议事实库（同级项目 `G:\git\sony-camera-protocol`，2026-12-31 迁出）

> **定位**：本仓库原有的协议规格（`docs/spec/` 7 篇脱敏改写）、Sony 官方 PDF 转写（`docs/sony-official/`）与协议资料盘点（`devdocs/design/05-reference-protocol-inventory.md`），已于 2026-12-31 **全部重写整理并迁出**到独立项目 `G:\git\sony-camera-protocol`（MIT，15 个 md / 约 2350 行）。本仓库不再保留协议规格正文、完整码表或官方 PDF 转写副本；**查协议事实一律去该项目**。

| 入口（均在 `G:\git\sony-camera-protocol\`） | 内容 |
|---|---|
| `INDEX.md` | **总索引（先读这里）**：按功能性质分类的文档地图、60+ 条主题速查（直达章节锚点）、码值速查、4 条阅读路径、核实状态图例 |
| `docs/00..10-*.md` | 12 篇分类文档：总览 / 传输与发现 / 握手与会话 / 事务与事件 / 操作码 / 设备属性 / 控制与拍摄 / 取景与 PostView / 媒体传输 / 连接层 / 机型与验证 |
| `docs/appendix-codes.md` | 完整码表：139 属性码 / 33 操作码 / 31 控制码 / 26 事件码 / 37 响应码 / 15 包类型 / 22 数据类型 / 41 对象属性码（76 类 / 1139 项） |
| `CODE_MAP.md` | A/B/C/D 四档参考项目的文件级索引、关键常量落点、文档↔来源对照表、红线与检索留痕 |
| `README.md` | 项目定位、目录、读法、贡献者名单、来源致谢、许可与红线 |

**怎么用**：按 `INDEX.md` 的「主题速查」直达对应功能域文档的锚点；每条事实已标 **A 实机 / B 只读枚举与规格 / C 第三方实测 / D 官方 PDF** 的来源与核实状态，非 A 级一律「待实测」。把结论用于本仓库实现时，按 §5 步骤 2 留痕（写明「协议事实库 + 文档名 + 章节/锚点 + 核实状态」），并仍受 §2.1 clean-room 约束。原 `docs/sony-official/INDEX.md` 的 12 条按主题速查已由该项目 `INDEX.md` 取代。

**红线（不可协商）**：
- Sony 官方 4 份 PDF 与其转写 MD 版权归 Sony Corporation，**已从本仓库清理**；不得重新拷回本仓库、不 `git add` 到公开仓库、不随文档站发布、不并入产品分发物。
- **不得**把官方转写内容或协议事实库的 D 档资料当作 `packages/protocol` 等实现的码值依据；Sony 从未公开 `0x92xx` / `0xD2xx` 原生码表，4 份全文检索 `D296` / `0xD2E8` / `SDIO_` / `0x9207` 均无命中，协议事实仍只依据 §2.1 允许来源（公开资料、外部规格、用户实机抓包）。
- 需要原生命令语义时，官方 `Camera Remote Command` 的 Command Reference 需自行在官网登记下载；不得假称其为「已公开的 SDIO 码表」。
- 非 A7C 实测（多为 α6700）的语义不得外推到本仓库 V1 机型；跨机型禁令见该项目 `docs/10-hardware-and-verification.md`。

## 8. 环境现状（2026-12-28 核查）

- 工具链都在本机，只是不在默认 PATH：
  - Flutter 3.27.0 / Dart 3.6.0：`~/flutter/bin`
  - JDK 17（含 `javac`）：`~/opt/jdk-17`
  - Android SDK（platforms 34/35、build-tools 33/34）：`~/android-sdk`
  - Gradle 8.9 已缓存：`~/.gradle/wrapper/dists`
- 使用前设置：`export PATH="$HOME/flutter/bin:$HOME/opt/jdk-17/bin:$PATH"`、`JAVA_HOME="$HOME/opt/jdk-17"`、`ANDROID_HOME="$HOME/android-sdk"`。
- `python3` 3.13 可用。
- UI 基座：`/media/edo/data/git/phonekit`（Flutter package，v0.1.0；`app` 以相对 path `../../phonekit` 依赖）。
- 代理注意：本机若设置了 `HTTP_PROXY`/`HTTPS_PROXY`，`flutter test` 需加 `NO_PROXY=localhost,127.0.0.1`，否则 flutter_tester 的 WebSocket 会走代理失败。
- 文件系统注意：`/media` 是 FUSE 挂载，`aapt2` 直接写 `app/build` 可能报「不允许的操作」；打包前把 `app/build` 临时指向本地磁盘（或把仓库放到 ext4）即可，build 产物不入库。

## 9. 不要做

- 不要把外部目录的文件整段复制进来，也不要 `git add` 任何 `decompiled*`/`smali*`/`*.apk`/`*.so`/原始 pcap；不要拷贝 GPL-3.0 参考项目的代码（见 §7.1）。
- 不要往 `packages/protocol` 加第三方依赖或 Flutter 依赖；不要把协议逻辑写进 `camera_platform`；不要把 50ni-image 业务写进 `phonekit`。
- 不要编造实测结果、固件版本、错误码含义；不确定就写「待验证」并列入 `PROGRESS.md` §3。
- 不要同时改多个里程碑的任务（一个提交一个主题）；不要跳过 `PROGRESS.md` 的更新。
- 不要跳过 §5 步骤 2 的参考项目检索，直接凭猜测从零设计功能；查过但没命中也要留痕。
- 不要在本仓库重建 `docs/spec/` / `docs/sony-official/`：协议事实与官方资料转写统一在 §7.3 的 `G:\git\sony-camera-protocol` 维护；不要把官方转写内容当作协议码值依据或提交到公开仓库。
