# PROGRESS —— 50ni-image 进度跟踪

> **本文件是本项目进度的唯一真相源。** 任何任务完成、里程碑状态变化、决策产生、阻塞变化，都必须在本文件落一笔。
> 计划内容本身见 [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md)；本文只记录「现在在哪」。

| 项 | 值 |
|---|---|
| 截至日期 | 2026-12-30 |
| 当前阶段 | **M1 完成**：M1-1～M1-6 全部实现并在本机 2.03 真机验证通过（持久 GUID 握手 + `GetDeviceInfo` + `0x9209` 属性表 96–97 项逐条打印 + 收到 `0xC203` 事件）；`0x9209` 数据集实测补上 8 字节头并入库真机 dump fixture；M0 余 B2（②③④）与 B3 抓包等用户。真机诊断实验代码已清理并补测提交（`PtpObjectInfo`、存储枚举/对象信息/删除/按键控制/内容传输模式会话 API + `CameraDiagnostics`，默认不启用；B2 ②③④ 结论仍未闭环，见 §7 2026-12-29 清理条）。外部参考项目调研与浅克隆代码地图完成（SonyCompanion / a7c_custom_lut / a7c-lut-studio / sevensee，评估见 `docs/REFERENCE_PROJECTS.md`、代码地图见 `devdocs/design/04-reference-code-map.md`，决策 D22/D23/D25）；**M2 连接体验已实现（M2-1～M2-5）**：`camera_platform` 网络绑定/权限/MulticastLock/事件流、Dart 发现服务与连接控制器、连接页，全仓库离线回归全绿 + debug APK 构建通过；**真机验收 1/3 通过**（自动发现并握手成功，5GHz 热点 5825MHz 实测确认；断 Wi‑Fi 重连、权限拒绝降级待用户），启动闪退已修复（`b6d8ba8`）；**M3 取景与状态已实现（M3-1～M3-3，离线全绿，真机已确认能显示取景画面，帧率/模式跟随/回前台待验）**：协议层 LiveView 三档 JPEG 解析 + 33ms 轮询器（帧队列 1）+ `CameraStatus`，App 取景页/状态栏/生命周期 pause-resume/连接页「进入取景」入口，决策 D26；**M4 拍摄与录像已实现（M4-1～M4-4 协议层 + App 层，离线全绿，真机未验）**：快门/录像控制序列、事件驱动属性确认、能力探测参数读写（`0x9205`）、PostView 分片下载，决策 D27；**M4 App 层已接入**（决策 D28）：`CaptureSession` 抽象 + `LiveSession` 扩展、`CaptureController`、取景页快门/录像/参数按钮 + 参数面板 + PostView 预览弹窗 |
| 当前里程碑 | M1 · 协议核心（**完成**）→ M2 · Flutter 外壳与连接体验（**实现完成，真机验收 1/3**）→ M3 · 取景与状态（**实现完成，真机已见取景画面，余项待验**）→ M4 · 拍摄与录像（**实现完成，离线全绿，真机未验**） |
| 总体完成度 | 里程碑 1/8（M1 完成）；M0 2/6 任务完成（M0-4、M0-6），M0-3 工具完成待实测 fixture；M1-1～M1-6 全部完成并真机验证（M1-5 真机 96–97 项属性打印 + 真机 dump fixture）；M2-1～M2-5、M3-1～M3-3 实现完成（真机待验收）；M4-1～M4-4 协议层 + App 层实现完成（真机未验）；协议规格 `docs/spec/` 8 篇 + 抓包手册 + 参考项目评估 1 篇 + 外参笔记 1 篇 + 参考代码地图 1 篇已就绪；Dart 约 10486 行（lib，测试另约 7043 行）/ Kotlin 约 505 行；Dart 单测 194（protocol 134 / replay 9 / device 5 / app 39 / plugin 7）+ Python 23；回放 fixture 1（合成）/ 实测 0（另有真机属性 dump golden 1：`a7c_2.03_properties.bin`） |
| 仓库 | `/media/edo/data/git/50ni-image`（branch `main`，remote `origin` = `git@github.com:edouardlicn123/50ni-image.git`） |
| 最近一次提交 | 本次：修复真机「已拍摄但预览获取失败」——PostView 改为直接轮询 `GetObjectInfo(0xFFFFC001)`（空数据=未生成→出现新文件名即下载），不再依赖 `0xD215` bit15；纠正 `0xD215` 语义（bits0..14 为待取文件数）；新 debug APK 已装到手机（2026-12-30 16:30，决策 D30，见 §7 最新条）；此前 `f29e212` 修 Wi-Fi 检测闪退/红屏（D29）；此前 `b58bfee` 交接收尾（`a8726c6` APK 15:51 装机 + HANDOFF 更新）；此前 `a8726c6` M4 App 层接入（取景页快门/录像/参数按钮、参数面板、PostView 预览；决策 D28）；此前 `5be2ec7` 取景错误上浮与诊断显示（真机已确认取景画面可见，见 §7 最新条）；`13b7e38` M3 取景与状态实现（协议层 LiveView 解析/轮询/状态 + App 取景页）；此前 `bc959e5` 浅克隆参考项目代码地图与真机 5GHz / 属性项数回填，此前 `b6d8ba8` 修复 M2 真机启动闪退（`NetworkCallback` 线程切主线程）、`3dcd0d0` M2 进度文档、`0262f3f` app 连接体验、`37fbf3c` camera_platform 网络底座（决策 D24） |

---

## 1. 里程碑总览

| 里程碑 | 内容 | 估算 | 状态 | 完成度 | 验收口径（摘要） | 证据 / 备注 |
|---|---|---|---|---|---|---|
| **M0** | 验证与回放底座 | 3 天 | **进行中**（部分阻塞：实机项等用户；离线部分已完成） | 2/6 任务完成（M0-4、M0-6）；M0-3 工具完成、实测 fixture 待 B3 | 4 项实机验证有结论；3 组抓包并转出 fixture；回放引擎重放一次完整握手（`dart test`）；LICENSE 就位 + Flutter 工程骨架 | M0-4 `9fbcf89`；M0-6 `e848d81` + `e098a1b`（debug APK 已装到 GIA-AN00 / Android 12 启动通过）；M0-3 `0ca8de7`；docs/spec + 抓包手册见本次提交；见 §2 |
| M1 | 协议核心 | 5 天 | **完成** | 6/6 任务完成（M1-1～M1-6 全部实现并真机验证） | 回放全流程通过；单测 ≥ 40（已达 87）；真机探测屏连上并打印设备信息 + 属性表（2.03 实测 97 项）+ 收到事件（已通过） | `packages/protocol`：`packet/*` 编解码、`SocketTransport`、`FrameChannel`、`TransactionEngine`、`EventChannel`/`Handshake`/`CameraSession`（事件泵、SDIO 初始化状态机、`DeviceInfo` 解码、属性表拉取 `0x9209` 与 `refreshProperties`）、`session/guid_store.dart`（`GuidStore`/`MemoryGuidStore`/hex 解析与掩码）、`session/pairing.dart`（`PairingIdentity`/`Pairing`/`PairingGuidance`/`PairingRequiredException`）；`sdio/property_codec.dart` + `model/device_property_code.dart`；`packages/device` 的 `A7cProfile`/`CameraCapabilities`；App `services/guid_store.dart` + `camera_platform` SharedPreferences；全部真机 2.03 通过；`0x9209` 实测 8B 头 + 97 条（`GetSet=1` 48、可写 31），真机 dump 脱敏为 `packages/protocol/test/fixtures/a7c_2.03_properties.bin`；见 §7 2026-12-29 M1 收尾条 |
| M2 | Flutter 外壳与连接体验 | 4 天 | **待验收**（实现完成，真机 1/3 通过） | 5/5 任务实现（M2-1～M2-5），1/3 真机验收项 | 自动发现并连上；断 Wi-Fi 重连成功；权限拒绝有可读提示 | 依赖 M1；离线全绿（Dart 145 + Python 23）+ debug APK 构建通过；① 自动发现并握手成功已实测（App 显示「握手成功 · 当前阶段：connected」，原厂 P2P 热点 5GHz/5825MHz）；② 断 Wi‑Fi 重连、③ 权限拒绝降级待用户按 `HANDOFF.md` 验收（Android 12/SDK31 下 `NEARBY_WIFI_DEVICES` 不适用） |
| M3 | 取景与状态 | 3 天 | **部分验收**（真机已见取景画面，帧率/模式跟随/回前台待相机充电后验） | 3/3 任务实现（M3-1～M3-3） | 取景 ≥ 10fps；相机模式切换 UI 跟随；回前台不黑屏 | 依赖 M2；`packages/protocol`：`liveview/live_view.dart`（三档 JPEG 解析 + 零拷贝视图）、`liveview/live_view_poller.dart`（33ms 节流、队列长度 1 合并、连续错误预算、可取消延时 Timer 防暂停残留）、`liveview/camera_status.dart`（8 项状态标签 + 曝光/快门格式化）、`CameraSession.getObject(0x1009)`、`OperationCode.getObject`；`app`：`data/live_view_controller.dart`（持久会话 `LiveSession`、`0xC203`/`0x4006` 合并刷新、pause/resume/close/reconnect）、`features/liveview/live_view_page.dart`（黑底取景 + 状态栏 8 chip + 生命周期）、连接页「进入取景」入口、l10n 6 条；测试：protocol +13（`live_view_test.dart` 12 + 轮询器并发回归 1，共 117）、app +7（`live_view_test.dart` 5 controller + 2 widget，共 22）+ widget_test 断言「进入取景」；**真机 ≥10fps 与模式切换待用户验收** |
| M4 | 拍摄与录像 | 5 天 | **实现完成，待真机验收** | 协议层 4/4 + App 层完成（取景页控件/参数面板/PostView 预览，离线测试 11 个） | 真实拍照成功；录像 10s 起停事件一致；改 3 个参数相机确认 | 依赖 M3；`packages/protocol`：`capture/shooting_controller.dart`（S1↓ 160ms → S2↓ 80ms → S2↑ → 40ms → S1↑ → 60ms settle，失败也释放、`RequestOneShooting`）、`capture/recording_controller.dart`（`MovieRecButton` 80/80ms 点按 + `0xD21D` 事件/轮询确认、`0xD261` 时长）、`capture/property_controls.dart`（`PropertyControl`/`PropertyEditor` 能力探测、可选值与范围校验、`0x9205` 写后确认）、`capture/post_view.dart`（`ShootingFileInfo 0xD215` 等待 + `GetObjectInfo(0xFFFFC001)` + `GetPartialObject(0x101B)` 分片）、`capture/property_watcher.dart`（事件唤醒 + 200ms 轮询兜底）、`capture/capture_exception.dart`（阶段/响应码/排障提示）；`CameraSession.setProperty/getPartialObject`、`DevicePropertyRecord` 写校验与可选值；测试 `capture_test.dart` 16 个（协议 133）；**App 参数面板/快门/录像 UI 已接入（离线全绿），真机未验** |
| M5 | 卡内浏览与下载（智能控制） | 5 天 | 未开始 | 0% | 浏览 100+ 项不崩；下 JPEG+视频成功；杀进程可续传 | 依赖 M4；结论受 M0-1 影响 |
| M6 | 全量存取：PC Remote 与 USB | 4 天 | 未开始 | 0% | PC Remote 下到 ARW；USB MTP 读旧 ARW；删除结论落地 | 依赖 M5；结论受 M0-1 影响 |
| M7 | 打磨与发布 | 4 天 | 未开始 | 0% | v1.0.0 tag；新用户照 README 5 分钟连上；诊断包可脱敏导出 | 依赖 M6 |

> 状态取值：`未开始 / 进行中 / 阻塞 / 待验收 / 完成`。

---

## 2. 当前焦点：M0 余项（等用户）/ M3+M4 真机验收

M0 是**唯一需要真相机**的阶段；其余开发可离线（假相机 / pcap 回放）推进。M4 协议层与 App 层均已实现、离线全绿；**最新 debug APK（`a8726c6`）已于 2026-12-30 15:51 用 `adb install -r` 安装到手机（GIA-AN00，`dev.fiftyni.image`）**，真机焦点为相机充电后做 M3 三项验收与 M4 真机验收（真实拍一张、录像 10s 起停、改 3 个参数相机确认），以及 M0 余项 B2/B3（等用户）。交接文档 `devdocs/HANDOFF.md` 已按此刻现场更新，可直接交给下一位 AI/开发者接手。

### 2.1 M0 任务清单

| # | 任务 | 负责 | 状态 | 产出 / 证据 |
|---|---|---|---|---|
| M0-1 | 4 项实机验证（配对入口 / 卡内枚举 / `DeleteObject` / 录像键事件） | 用户 | **部分完成**（① 配对入口已实测；②③④ 7 轮真机实验未闭环，待用户看相机状态/抓包） | 结论回填 `docs/A7C_CAPABILITY.md` §5；见 §3 B2 |
| M0-2 | 抓 3 组包（握手全序列 / 拍+录 / 下载） | 用户 | 未开始 | 原始 pcap 放 `captures/`（gitignore），脱敏后入库 |
| M0-3 | `tools/pcap2fixture.py` + `tools/redact.py` | AI | **进行中**（工具完成；实测 fixture 等 B3） | `tools/`：`redact.py`/`pcap2fixture.py`/`pcapio.py`/`ptpip.py`/`synth_capture.py`/`test_tools.py`，23 个单测通过；合成 fixture `packages/protocol_replay/test/fixtures/synthetic_handshake.jsonl`（33 包）已入库；3 个实测 fixture 待抓包（B3） |
| M0-4 | `packages/protocol_replay` 回放引擎 | AI | **完成** | `packages/protocol` 补 `Transport` 接口；`protocol_replay` 实现 `Fixture` JSONL v1 解析 + `ReplayCamera`/`ReplayTransport`（全局顺序匹配、s2c 突发回放、跨通道事件、语义校验、截断清晰报错）；`dart test` 9/9 通过，含 `synthetic_handshake.jsonl` 33 包完整握手回放（Init 双连接 → Probe → SDIO 三步 → GetExtDeviceInfo → GetDeviceInfo 137B 分段重组 → GetStorageIDs → `0xC203` 事件 → 属性刷新）；设计见 `devdocs/design/02-replay-engine.md`（D14） |
| M0-5 | 冻结计划 + 记录 A7C 固件版本 | 双方 | **完成** | 计划已定稿（`IMPLEMENTATION_PLAN.md`）；本机固件 2.03 已写入 §3 B1 |
| M0-6 | 仓库就绪：`LICENSE`(Apache-2.0) + `NOTICE`、`.gitignore`、Flutter 工程骨架（`app/` + `packages/*` + `camera_platform`）、接入 `phonekit` | AI | **完成** | `LICENSE`/`NOTICE` 已入库；工程骨架与会话基线见 `e848d81`（`dart test`×3、`flutter analyze`/`flutter test`、`flutter build apk --debug` 均通过）；debug APK 已 `adb install` 到实测机 GIA-AN00（Android 12 / SDK 31 / arm64），启动后进程与前台 Activity 正常、无崩溃（锁屏时截图为黑屏，UI 目视待解锁确认） |

### 2.2 可立即推进（不依赖相机与用户）

- [x] M0-6：`LICENSE`（Apache-2.0）+ `NOTICE` + Flutter 工程骨架 + 接入 `phonekit`
- [x] 从外部报告脱敏改写协议规格到 `docs/spec/`（8 篇：索引 + 分包/握手/事务/操作码/属性/事件与控制码/取景与媒体）
- [x] M0-3 两个 Python 工具 + 合成抓包自测（真实 fixture 待 B3）
- [x] M0-4 回放引擎（纯 Dart：`Transport` 接口 + `Fixture` 读取器 + `ReplayCamera`/`ReplayTransport`）
- [x] 向用户提供抓包与实机验证操作手册（`devdocs/capture-manual.md`，B6）

---

## 3. 阻塞与待用户输入

| # | 事项 | 影响 | 状态 |
|---|---|---|---|
| B1 | 用户本机 A7C **固件版本**（`docs/A7C_CAPABILITY.md` §1 的 2.02 为第三方参考机版本） | 写入能力评估与诊断基线 | **已回复**：本机固件 **2.03**（2026-12-29 手机直连相机 AP，读 `192.168.122.1:64321/DigitalImagingDesc.xml`）；同次读到 `X_PTP_Versions=3.00`、`X_PTP_PairingNecessity=Unnecessary`（与参考机 2.02 的 `Necessary` 不同，已写入 `docs/A7C_CAPABILITY.md` 与 `docs/spec/01`、`02`） |
| B2 | 4 项实机验证结论（见 `docs/A7C_CAPABILITY.md` §5） | R1/R2 走向：配对能否第三方完成、智能控制能否枚举卡内、删除是否可用 | **部分完成**：①配对入口已实测（2026-12-29，本机 2.03 + 本项目 App 随机 GUID：直接 `InitCommandAck`，无需官方 App 配对）；②卡内枚举、③删除、④录像键做了 7 轮真机实验但**均未闭环**（`SetContentsTransferMode(2,1,0)` 被接受且 `0xD295=1`，但同会话 `GetStorageIDs`/`GetObjectHandles` 仍 `0x2013`；`DeleteObject(0xFFFFFFFF)` 探测超时 `0x2017`；`MovieRecButton` 请求全 `0x2001` 但 `MovieRecordingState` 恒 0、无事件——疑与相机当前档位/模式有关，需用户看相机屏幕确认）；实验记录见 [HANDOFF.md](HANDOFF.md) §3，实验代码已清理提交并默认关闭。**新增核查方向（参考项目，待用户核实）**：② 先核对 `GetDeviceInfo` 的 31 个操作码是否含 `0x923B`–`0x923E`（RemoteTransfer，不锁相机）；④ 核对 `0x500E` 是否在视频档，A7C 的 `0xD21D` 为 `Range 0..2 / DispOnly`、`0xD21F` 是 FELock（不是新机型的录像状态）——见 §4 D22、`docs/REFERENCE_PROJECTS.md` §5 |
| B3 | 3 组抓包（需笔记本共享热点 / 中继，约 30 分钟） | 协议细节从「静态推断」升级为「实测」；回放 fixture 的唯一来源 | **等用户执行** |
| B4 | 构建环境：JDK 17（`~/opt/jdk-17`）、Android SDK（`~/android-sdk`）、Gradle 8.9 缓存、Flutter 3.27（`~/flutter`）都在本机，只是不在 PATH | 不阻碍；设置 `JAVA_HOME`/`ANDROID_HOME`/`PATH` 即可 | 已查清并打通：① 本机 fd 级时间戳调用（`futimes*`/`futimens`）被限制返回 EPERM，Gradle `Files.copy(COPY_ATTRIBUTES)` 会失败 → 用 `LD_PRELOAD` shim 覆盖 `futimes`/`futimesat`/`futimens` 为 no-op；② `/media` 为 FUSE（aapt2 写入受限）→ 在 `/tmp` 的仓库副本构建（`/tmp/50ni-build`，`phonekit` 软链为兄弟目录）；`adb` 在 `~/android-sdk/platform-tools/adb`，手机 GIA-AN00（Android 12 / SDK 31 / arm64）已安装并启动骨架 APK |
| B5 | 包名 / `applicationId` 未定 | 建工程需先有占位值 | 暂用 **`dev.fiftyni.image`**（D12）；注意原建议 `dev.50ni.image` 不合法（Android `applicationId` 每一段必须以字母开头）。定稿待用户确认 |
| B6 | 抓包操作手册 | 用户执行 B3 的前置 | **已完成**：`devdocs/capture-manual.md`（组网、三段抓包、脱敏转 fixture、4 项实机验证、回填清单、速查命令） |

---

## 4. 决策记录（已拍板）

| # | 日期 | 决策 | 依据 |
|---|---|---|---|
| D1 | 2026-12-28 | 主路线 **A：PTP/IP + SDIO 扩展（TCP 15740）**，不依赖 Sony 签名 | `docs/OPEN_SOURCE_APP_PLAN.md` §0 |
| D2 | 2026-12-28 | 目标机型**仅 ILCE-7C（A7C）**，单机验证；兼容性靠能力探测 | 用户拍板 1 |
| D3 | 2026-12-28 | 首个形态直接做 **Android App**（协议层做成可复用纯 JVM 模块） | 用户拍板 2 |
| D4 | 2026-12-28 | 图片存取范围「全部」：缩略图/JPEG/ARW/视频/删除（删除待 M0 验证）/不做上传 | 用户拍板 3 |
| D5 | 2026-12-28 | 视频控制范围「全部」：起停 + 曝光/对焦等参数 | 用户拍板 4 |
| D6 | 2026-12-28 | 许可证 **Apache-2.0**；`NOTICE` 声明与 Sony 无关 | 用户拍板 5 |
| D7 | 2026-12-28 | 可接受 **CrSDK** 作为新机型补充路线（不进 V1） | 用户拍板 6 |
| D8 | 2026-12-28 | **clean-room 红线**：反编译产物不进仓库；只用协议事实 | `AGENTS.md` §2 |
| D9 | 2026-12-28 | 项目落到 `/media/edo/data/git/50ni-image`；文档分 `docs/`（对外）与 `devdocs/`（开发内部），进度以 `devdocs/PROGRESS.md` 为准 | 本次迁移 |
| D10 | 2026-12-28 | 文档中外部分析产物统一以只读路径 `/home/edo/imedecode/` 引用，不拷贝 | 本次迁移 |
| D11 | 2026-12-28 | **架构定型：方案 B —— Flutter UI + 纯 Dart 协议包（零第三方依赖）+ `camera_platform` 薄 Kotlin 插件只做系统胶水**；UI 基座复用 `/media/edo/data/git/phonekit`（path 依赖）。替代 D3 中「协议层做成纯 JVM 模块」的约定 | `devdocs/design/00-ui-stack-decision.md`（A/B/C 对比） |
| D12 | 2026-12-28 | 工程骨架约定：`applicationId`/namespace 暂用 `dev.fiftyni.image`（B5 留待确认，`dev.50ni.image` 非法）；`app` 包名 `fifty_ni_image`；Gradle 8.9 / AGP 8.7.3 / Kotlin 2.2.0 与本机已有 Flutter 工程一致；`minSdk 26` / `targetSdk 35`；`phonekit` 以相对 path `../../phonekit` 依赖 | 本次骨架提交 |
| D13 | 2026-12-28 | **fixture 格式 v1（JSONL）与脱敏约定**：头记录 + 每包一行（`seq/t/conn/dir/type/len/hex` + 尽力解码字段）；`Data`/`EndData` 默认按 256 字节截断；脱敏一律等长替换，GUID 用 `…0001`/`…0002`、FriendlyName 用 `client/camera`+`x`、序列号与文本隐私用 `x`/`0` 占位；`pcap2fixture.py` 写入前残留校验不过则拒绝 | `devdocs/design/01-fixture-format.md`、`tools/README.md` |
| D14 | 2026-12-29 | **回放引擎语义（M0-4）**：`Transport` 接口归 `packages/protocol`（仅 4 方法，真机 `SocketTransport` 与回放 `ReplayTransport` 共用）；`ReplayCamera` 按 fixture 全局 `seq` 严格匹配客户端 `c2s`（类型一致；OperationRequest 校验 phase/op/tid/params；InitEventRequest 校验 connectionNumber；InitCommandRequest 只校验类型），匹配后按序回放后续 `s2c` 突发（跨通道事件按时序落入各通道缓冲）；忽略 `t`、不改写响应；截断包回放报 `ReplayException` 提示 `--max-data-bytes 0` | `devdocs/design/02-replay-engine.md` |
| D15 | 2026-12-29 | **对外协议规格基线 `docs/spec/` v1**：由外部只读报告脱敏改写为 7 篇协议文档（索引 + 分包/握手/事务与响应码/操作码/属性数据集/事件与控制码/取景与媒体），只保留协议事实、标注「待实测」项，不含任何内部类名/源码位置/私有实现细节 | `docs/spec/README.md` |
| D16 | 2026-12-29 | **不依赖官方 App 做真机验证**：把 M1-1 编解码 + `SocketTransport` + `HandshakeProbe` 直接落进 `packages/protocol`，并在 App 连接页做探测屏自动对 `192.168.122.1:15740` 发握手 | 2.03 真机实测：随机 GUID 直接通过，无需 IEM；探测屏后续作为 M2 连接流程的调试入口保留 |
| D17 | 2026-12-29 | **协议层分层落位**：`event/EventChannel`（事件通道连接、`InitEventRequest/Ack`、后台事件泵、Probe 自动应答、`CameraEvent` 编解码）→ `session/Handshake`（命令/事件双通道初始化，产出 `HandshakeResult`）→ `session/CameraSession`（状态机 `connecting/handshaking/initializing/ready/closing/closed/failed`、`SessionMode` 三路径、SDIO 三步 + `GetExtDeviceInfo`、可选非致命 `GetDeviceInfo`、`CloseSession`）；`HandshakeProbe` 仅作探测屏适配层 | `packages/protocol`；App 连接页无需改动即复用新会话层；事件 `0xC203` 在真机初始化期间即被 `EventChannel` 收到 |
| D18 | 2026-12-29 | **属性模型（M1-5）**：`DevicePropCode` + `devicePropertyTable` 共 139 行（含 `0x0000` 占位，138 项具体属性）；`sdio/property_codec.dart` 统一编解码 `0x9209` 数据集与 `0x9205` 值（INT8..UINT32→`int`、INT64/128 与 UINT64/128→`BigInt`、STR→PTPString、数组→`List<Object>`；Range/Enumeration 按记录 `dataType` 宽度）；`DevicePropertySet` 按属性码缓存并支持增量合并；`CameraSession` 初始化默认拉 `0x9209 [0]`（失败/解析失败非致命并记日志），`refreshProperties({changesOnly})` 支持 `[1]`/`[0]` 刷新；`A7cProfile`/`CameraCapabilities` 从 `DeviceInfo` + 属性表推导能力，不硬编码。`FormFlag` 3/4/5/6/254/255 暂按仅标志字节保留，待实测校正 | `docs/spec/05` 已同步；真机属性条数与布局待用户用探测屏验证 |
| D19 | 2026-12-29 | **GUID 持久化与配对引导（M1-6）**：`GuidStore` 抽象（纯 Dart 包零依赖）+ `MemoryGuidStore` + hex 解析/掩码（日志只打前 4…后 4 位）；`PairingIdentity` 首次 `resolve()` 生成并写入、损坏（非 16B）自动重建、`reset()` 仅用户主动重置；`Pairing` 用持久 GUID 走 `CameraSession`，`InitFail reason=1/2` 有限次重试，`reason=0` 或重试耗尽抛 `PairingRequiredException` + `PairingGuidance`（相机允许确认后用同一 GUID 重试，**不自动换 GUID**）；Android 由 `camera_platform` 插件读写 `SharedPreferences`（prefs `fifty_ni_image` / key `initiator_guid`），App `CameraPlatformGuidStore` 在通道缺失时降级为不持久化；连接页显示掩码 GUID 与配对引导卡片 | `packages/protocol/lib/src/session/{guid_store,pairing}.dart`；真机重启验证 GUID 复用 |
| D20 | 2026-12-29 | **`0x9209` 数据集实测修正**：DataIn = 8 字节头（`u32 recordCount` + `u32 reserved`，2.03 实测为 0）+ `recordCount` 条记录；`DevicePropertyCodec.decode` 要求长度 ≥ 8 且解析记录数等于 `recordCount`，`encode` 写同样的头（外部报告「无总计数」与实测不符，以实测为准）。`[1]` 增量刷新实测同样带 8 字节头（见 §7 2026-12-29 实验条），按同格式解析。本机 2.03 `[0]` 实测 3626B / 97 条：参考表 139 行命中 81，表外 16 码（`0xD268/0xD269/0xD26B–0xD270/0xD279–0xD280`，暂显示 `Unknown(0x....)`）；`FormFlag` 仅见 0/1/2；能力门控以相机实际上报集合为准 | 真机日志「属性表：97 项（可写 31，DataIn 3626B）」+ golden fixture 单测；`docs/spec/05`、`docs/A7C_CAPABILITY.md`、`tools/synth_capture.py`、`synthetic_handshake.jsonl` 同步 |
| D21 | 2026-12-29 | **真机诊断 API 收归协议包（默认不启用）**：`OperationCode` 补 `GetStorageIDs/GetObjectHandles/GetObjectInfo/DeleteObject/GetPartialObject`，`SdioOperationCode` 补 `0x9205/0x9207/0x9212`，新增 `ControlCode`/`ControlValue` 与响应码名称；`PtpObjectInfo` 编解码；`CameraSession` 增 `executeRaw/getStorageIds/getObjectHandles/getObjectInfo/deleteObject/controlDevice/setContentsTransferMode`；`CameraDiagnostics` 实验套件（A=`0x9209 [1]`、C=录像键抽样、R=内容传输模式+枚举+仅删实验期间新建对象）默认关闭（`HandshakeProbe.runExperiments=false`，`CameraDiagnostics.runContentsTransfer=false`），App 常规连接路径不触发任何实验或删除 | `packages/protocol` 新 API 单测 + `FakeCamera` 补对象/DataOut 支持；`docs/spec/05` 回填 `[1]` 头 |
| D22 | 2026-12-29 | **外部参考项目纳入只读参考**：记录 `Zephyr73/SonyCompanion`、`edwardvon/a7c_custom_lut`（含 `phonelink/IMPLEMENTATION.md`）、`chanhf/a7c-lut-studio` 为外部参考（均 GPL-3.0，与本项目 Apache-2.0 不兼容）：**只借协议事实与思路，不拷代码**；**不采用**机身模组/固件补丁/A7C 的 LUT 渲染（超 V1 范围、触及 clean-room 红线）；M2 吸收网络绑定/发现/扫码，M5 备选 DLNA 64321（JPG/视频、RAW 需模组），B2 ② 新增 RemoteTransfer 核查方向、④ 新增模式/属性语义核查方向；引用事实须标来源与核实状态 | `docs/REFERENCE_PROJECTS.md`、`devdocs/design/03-external-reference-notes.md`、`docs/spec/04/07`、`docs/A7C_CAPABILITY.md` |
| D23 | 2026-12-29 | **补入 `ProductivityToys/sevensee`（SevenSee）为同赛道产品参考**：仓库仅 README + 安装指南（无源码、无 LICENSE，闭源），机内服务 + 配套 App 路线（固件 2.00）**不采用**；仅记录产品/交互思路（配对三入口、脱敏诊断反馈、安装器回滚/旁路）与 5 GHz 速度自述（~4.8 MB/s，属相机接入外部 5 GHz AP 且依赖机内服务，**不等于原厂 P2P 热点支持 5 GHz**，5 GHz 待核实项保留）；README 致谢转记作者 Productivity Toys 与 @SummerMrX（夏天） | `docs/REFERENCE_PROJECTS.md` §0/§4/§5/§6/§7、`devdocs/design/03-external-reference-notes.md`、`docs/A7C_CAPABILITY.md`、`README.md` |
| D24 | 2026-12-29 | **M2 连接体验实现（离线可测，真机待验收）**：`camera_platform` 加 `bindCurrentWifiNetwork`/`requestCameraNetwork`（`WifiNetworkSpecifier`，去 INTERNET capability）/MulticastLock/`NetworkCallback` 事件流与 Android 13+ `NEARBY_WIFI_DEVICES` 权限流；Dart 侧 `CameraDiscovery`（直连 `192.168.122.1` 优先 + SSDP M-SEARCH，可注入探测）+ `ConnectionController`（权限→绑定→发现→握手→`available`/`lost` 与回前台指数退避重连）；连接页接入发现列表/手动 IP/指定 SSID/配对引导，保留探测日志。Dart `dart:io` Socket 走相机网络靠进程级 `bindProcessToNetwork`（对应参考项目的 `network.socketFactory`）；只借思路不拷 GPL 代码。真机验收由用户完成，AI 不声称真机通过 | `camera_platform/lib/camera_platform.dart`、`camera_platform/android/.../CameraPlatformPlugin.kt`、`app/lib/data/{network_bridge,connection_controller}.dart`、`app/lib/services/camera_discovery.dart`、`app/lib/features/connect/connect_page.dart`、`app/test/*`、新增单测 20 个 |
| D25 | 2026-12-29 | **浅克隆参考代码地图 + 真机 5GHz / 属性项数回填**：只读检查 `/media/edo/data/git/{SonyCompanion,a7c_custom_lut,a7c-lut-studio,sevensee}/`（共 633 文件），产出逐文件行号级代码地图 `devdocs/design/04-reference-code-map.md`（含 4 项目模块/协议常量定位、源码互相矛盾的登记、明确排除项）；据本机 2.03 真机日志回填：① 原厂 P2P 热点 `DIRECT-auE1:ILCE-7C` 实测 **5GHz / 5825MHz**（信道 165），关闭 `A7C_CAPABILITY.md` §5 第 8 条待核实项，但 5GHz 实际吞吐上限仍待实测；② `0x9209 [0]` 属性项数随相机状态浮动（97 项/3626B/可写 31 与 96 项/3105B/可写 30 两次读数），客户端必须以 8B 头 `recordCount` 为准、不得写死项数；③ `SDIO_GetExtDeviceInfo(300)` 260B/258B 两次读数；④ `GetDeviceInfo` 31 操作码仍未 dump，RemoteTransfer 待核实项保留 | `devdocs/design/04-reference-code-map.md`（新）、`devdocs/README.md`、`docs/REFERENCE_PROJECTS.md`、`devdocs/design/03-external-reference-notes.md`（事实 26–29 + 矛盾登记）、`docs/A7C_CAPABILITY.md`、`devdocs/PROGRESS.md` |
| D26 | 2026-12-29 | **M3 取景与状态实现（离线可测，真机待验收）**：协议层 LiveView 走 PTP `GetObject(0x1009)` 取句柄 `0xFFFFC002`（不依赖 HTTP LiveView URL），三档宽松解析（原始 SOI / `u32 jpegOffset+u32 jpegSize` 头 8B 或 16B / SOI-EOI 扫描），`Uint8List.sublistView` 零拷贝；`LiveViewPoller` 默认 33ms 最小间隔、广播流 + 待发队列长度 1（只留最新帧）、连续错误 `maxConsecutiveErrors=15` 停轮询、可取消 `Timer` 实现 stop/resume 不留定时器、同一时刻只允许一个轮询循环；`CameraStatus` 从 `0x9209` 属性集推导电量/剩余张数/曝光模式/ISO/光圈/快门/曝光补偿/白平衡标签；App `LiveViewController` 通过 `Pairing` 开独立持久会话（连接页探测会话已关闭），监听 `0xC203`/`0x4006` 并合并刷新属性（刷新期间再来的事件合并为最多一次补刷），生命周期 `paused/inactive→pause`、`resumed→resume`，工具栏刷新走 `reconnect()`（先关后开）；`LiveViewPage` 用 `StreamBuilder` + `Image.memory(gaplessPlayback)`，连接页 `connected` 后显示「进入取景」。已知取舍：M3 真机验收前不处理 PTP 单会话与其它页面并存问题；实时解码首版未下放 isolate，若真机卡顿再优化 |
| D27 | 2026-12-29 | **M4 协议层实现（App 面板/按钮未做，真机未验）**：`packages/protocol/lib/src/capture/` 新增 `ShootingController`（`S1Button 0xD2C1`/`S2Button 0xD2C2`/`RequestOneShooting 0xD2C7`，固定时序 160/80/40/60ms 取自 SonyCompanion `triggerShutter` 参照值，释放步骤在失败时也尽力执行；控制事务不重试）、`RecordingController`（`MovieRecButton 0xD2C8` Down/Up 80ms，`0xD21D != 0` 视为录制中、`0xD261` 为秒数，`0x9209 [1]` + `0xC203/0x4006/0x400D` 事件确认，超时给排查提示）、`PropertyControl`/`PropertyEditor`（由 `0x9209 [0]` 能力探测生成可选值与写前校验，`SDIO_SetExtDevicePropValue 0x9205` 写后轮询确认；`0x500E` DispOnly 不可写；AF 模式/区域标签来自外参枚举，A7C 实值待真机确认）、`PostViewClient`（`0xD215` bit15 就绪 + bits0..14 文件 ID，`GetObjectInfo 0xFFFFC001` 取大小、`GetPartialObject 0x101B` 分片默认 512KiB、上限 4MiB，超时/失败不否定快门结果）、`PropertyWatcher`（事件唤醒 + 200ms 轮询兜底）、`CaptureException` + `captureFailureHint`（0x2003/0x2005/0x200F/0x2013/0x2017/0x2019/0x201D/0xA803 中文排障提示）；`DevicePropertyRecord` 增 `writeBlockReason`/`selectableValues`/`validateWrite`；`CameraSession` 增 `setProperty`/`getPartialObject`；`FakeCamera` 支持 `controlRejections`/`propertyWriteRejections`/`objectInfos`/`objectPayloads` 与 `controlAttempts`/`propertyWrites`/`partialObjectCalls` 记录；测试 +16（`capture_test.dart`，protocol 133 全绿） |
| D28 | 2026-12-30 | **M4 App 层接入（离线全绿，真机未验）**：协议层抽取窄接口 `CaptureSession`（`CaptureSession` 由 `CameraSession implements`，`ShootingController`/`RecordingController`/`PropertyEditor`/`PostViewClient`/`PropertyWatcher` 改依赖接口），App `LiveSession` 扩展为 `implements CaptureSession` 并暴露 `LiveViewController.session` 与 `refreshStatus()`；新增 `CaptureController`（封装三控制器，状态/错误/PostView 结果，`writeProperty` 后用 `refreshStatus()` 同步状态栏）与 `PropertyPanel`（`PropertyControl.describe` 列出 8 项参数与可选值，点选走 `PropertyEditor.write` 0x9205 并显示确认/失败结果）；取景页新增底部控制条（参数按钮、录像按钮+录像中指示、快门按钮）与 PostView 预览弹窗，会话重连后自动重建 CaptureController；`PropertyWatcher`/`RecordingController` 的广播订阅取消改为 `unawaited(sub.cancel())`（测试假异步区中 await cancel 永不完成，取消本身同步生效）；补 `test/support/fake_capture_session.dart` 与 `capture_controller_test.dart` 11 个测试（app 22→33） | 全仓库离线回归：protocol 133 / replay 9 / device 5 / app 33 / camera_platform 6 / Python 23 全绿，analyze 无问题 |
| D29 | 2026-12-30 | **连接体验修复：按索尼 SSID 规律检测相机热点 Wi-Fi**：Android 插件新增 `scanWifiNetworks`（`WifiManager.startScan` + `getScanResults`，需 `ACCESS_FINE_LOCATION` 且系统定位开启；返回 `{networks:[{ssid,rssi}], error?}`，错误码 `permission_denied`/`location_disabled`/`wifi_disabled`）与 `hasWifiScanPermissions`/`requestWifiScanPermissions`（独立权限流，不放进入口 `runtimePermissions`，手动 IP 仍可在拒绝权限时使用）；Dart `CameraPlatform` 新增 `WifiNetworkInfo`/`WifiScanOutcome`/`WifiScanError`；`CameraDiscovery.isSonyCameraSsid`（正则 `^DIRECT-[0-9A-Za-z]{2,8}[:：](.+)$` + 索尼机型前缀 `ILCE/ILCA/DSC/ZV/FX/NEX/SLT`，兼容裸 `ILCE-7C`）与 `rankCameraWifiNetworks`（目标机型优先、信号强优先）；`ConnectionController.scanWifi()` 维护 `cameraWifiNetworks`/`visibleWifiNetworks`/`wifiScanMessage`/`wifiScanBusy` 并给出中文失败提示（定位权限/定位服务/Wi-Fi 未开）；连接页新增「检测相机 Wi-Fi」按钮（`scan-wifi-button`）、疑似相机热点卡片列表与密码弹窗，点选连接后自动 `discover` 并连接唯一端点；l10n 补 10 词条；Manifest 补 `ACCESS_FINE_LOCATION`/`CHANGE_WIFI_STATE`；测试：app +6（39）、camera_platform +1（7） | `camera_platform/.../CameraPlatformPlugin.kt`、`camera_platform/lib/camera_platform.dart`、`app/lib/services/camera_discovery.dart`、`app/lib/data/{network_bridge,connection_controller}.dart`、`app/lib/features/connect/connect_page.dart`、`app/test/*`、`camera_platform/test/*`；离线全绿 |
| D30 | 2026-12-30 | **修复 PostView 获取失败（真机首测 D29 后）**：真机拍照后提示「已拍摄，但预览获取失败：等待新拍预览(0xD215): 等待超时（8000ms）」；结合参考实现核实 ①`0xD215` 语义为「待取文件状态」（bit15 就绪、bits0..14 为待取文件数，不是文件 ID），②A7C 空闲时 `GetObjectInfo(0xFFFFC001)` 返回 OK+空数据、拍完后返回真实 `ObjectInfo`，`0xD215` 在部分机身不是可靠的完成信号。改为：`PostViewClient` 直接每 200ms 探测 `GetObjectInfo(0xFFFFC001)`，拍前 `snapshot()` 记录旧预览身份（文件名+大小+修改时间）避免误取旧图，出现新对象即 `GetPartialObject(0x101B)` 分片下载；`0xD215` 仅用于超时报错里的诊断信息；`CameraSession.getObjectInfo` 空数据改抛「对象尚未生成」；下载容错（声明大小偏大 1–2 字节时提前结束、JPEG SOI 校验、RAW 过大提示）；`ShootingController` 支持 `onLog`（App 默认 `[cap]` 输出到 logcat）；PostView 结果改为 `filename` 取代 `fileId`，预览弹窗显示文件名+大小 | protocol 134（+1 新增旧预览不误取测试）、app 39 全绿；APK 16:30 已装手机 |

---

## 5. 风险状态（详见计划 §6）

| # | 风险 | 状态 | 说明 |
|---|---|---|---|
| R1 | 第三方 App 无法完成 A7C 首次配对 | **已解除（本机 2.03 实测）** | 2026-12-29：随机 GUID 直接 `InitCommandAck`，无屏幕确认、无需官方 App；2.02 参考机为 `Necessary`，客户端保留 `InitFail` 兜底 |
| R2 | 智能控制模式拿不到卡内枚举 / RAW | **待验证（B2 ②③④ 实验未闭环）** | 2026-12-29 实验：`SDIO_SetContentsTransferMode(2,1,0)` 被接受、`0xD295 ContentsTransferEnableStatus` 0→1 并触发 `0xC203`，但同会话 `GetStorageIDs`/`GetObjectHandles`/`GetNumObjects` 仍 `0x2013 StoreNotAvailable`；`DeleteObject(0xFFFFFFFF)` 探测超时；录像键无效果。退路不变：旧图走 USB MTP，Wi-Fi 只做遥控 + 最新一张。**参考项目提示**：若 A7C 支持 RemoteTransfer `0x923B`–`0x923E`（判定：`GetDeviceInfo` 操作码含 4 码；不发 `0x9212`、不锁相机、4MB 分片下载），可能绕开 ContentsTransfer 的锁机与 `0x2013`；A7C 操作码列表待用户核实（D22） |
| R3 | 双模式互斥造成 UX 复杂 | 已知（确定性风险） | 连接页能力卡片 + 切换向导 |
| R4 | Wi-Fi ~1 MB/s | 已知（确定性风险） | 缩略图优先、队列+续传+速度显示 |
| R7 | 协议细节与静态分析有偏差 | **待验证**（B3） | 每个 opcode 先有回放用例再实现 |
| R11 | Flutter 后台执行受系统限制 | 已知（需对策） | 1MB 分片 + offset 持久化可续传；前台 Service 由 `camera_platform` 承载 |
| R12 | phonekit 业务耦合 / 依赖偏重 | 已知（可控） | 只用主题/widgets/l10n/权限基座；必要时拆 `phonekit_ui` 子包 |

---

## 6. 量化指标

| 指标 | 当前 | M1 目标 | M5 目标 |
|---|---|---|---|
| 代码行数（Dart + Kotlin，不含生成） | Dart 约 10486（lib）+ 约 7043（test）+ Kotlin 约 505（含 `camera_platform` 插件） | — | — |
| 单测数 | Dart 175（protocol 133 / protocol_replay 9 / device 5 / app 22 / plugin 6）+ Python 23（`tools/`） | ≥ 40（Dart）+ tools 保持全绿 | — |
| 回放 fixture 数 | 1（合成 `synthetic_handshake`）/ 实测 0（等 B3）；另 golden：真机属性 dump `a7c_2.03_properties.bin` | 3（实测）+ 合成 | — |
| 回放用例数 | 1 条完整握手回放（`replay_handshake_test.dart`，另含拆帧/乱序/错误 opCode/截断 4 条边界用例） | ≥ 1/opcode（用到的） | — |
| 版本 tag | 无 | `v0.1.0` | `v0.4.0` |
| 真机 smoke 通过项 | 4/8：①App ↔ 相机 2.03 握手全通（持久 GUID，免配对）；②GUID 持久化重启复用；③探测屏真机会话全流程：`GetDeviceInfo` 解码 + `0x9209` 属性表 96–97 项逐条打印 + 初始化期间收到 `0xC203` 事件；④M2 连接页自动发现并握手成功（App 显示「握手成功 · 当前阶段：connected」，原厂热点 5GHz/5825MHz） | — | — |

---

## 7. 进度流水（append-only，新条目加在最末）

### 2026-12-28 · 立项与路线拍板
- 完成 IEM 7.8.6 逆向分析（外部项目 `/home/edo/imedecode/`，产物 8 份报告）。
- 路线对比 A/B/C/D → 选 A（PTP/IP）；用户拍板 6 项（D2–D7）。

### 2026-12-28 · 计划成稿
- `OPEN_SOURCE_APP_PLAN.md`（立项准备）、`A7C_CAPABILITY.md`（A7C 能力边界）、`IMPLEMENTATION_PLAN.md`（M0–M7，约 9 周）。

### 2026-12-28 · 项目落地 50ni-image，文档结构建立
- 三份规划文档迁入本仓库：`OPEN_SOURCE_APP_PLAN.md`、`A7C_CAPABILITY.md` → `docs/`；`IMPLEMENTATION_PLAN.md` → `devdocs/`。
- 新建 `docs/README.md`、`devdocs/README.md`、`devdocs/PROGRESS.md`、`AGENTS.md`，重写根 `README.md`；修正文档内路径与 `sony-cam-oss` 旧名。
- **状态**：计划阶段完成 / 未开工；阻塞 B1–B3 等用户。本次文档变更**尚未提交 git**。

### 2026-12-28 · 上游分析项目 imedecode 文档结构对齐
- `/home/edo/imedecode/` 同构化：新增 `docs/`（6 份报告 + README）、`devdocs/`（`PROGRESS.md` + README）、`AGENTS.md`；总入口仍为 `PROJECT_INDEX.md`。
- 本仓库内对外部参考的引用同步改为 `/home/edo/imedecode/docs/...`（`ptpip_enums.json` 仍在根目录）；本仓库进度与状态无变化。

### 2026-12-28 · 文档基线提交：clean-room 表述清理 + 仓库就绪启动
- `docs/` 清理：移除 IEM 内部类名/方法名/源码分析痕迹与 `DeveloperID` UUID 片段；固件版本口径统一为「第三方参考机 2.02，用户本机待回填（B1）」；`OPEN_SOURCE_APP_PLAN.md` 外部参考路径改指 `AGENTS.md` §7。
- 仓库基线：新增 `.gitignore`（`captures/`、`*.pcap*`、Gradle/Android 构建产物等），防原始抓包误入库。
- 计划对齐：`IMPLEMENTATION_PLAN.md` M0 任务表补齐 M0-6 并修正验收口径；本文件 M0 状态改为「进行中（部分阻塞）」、M0-6 改为进行中。
- **下一步**：补 `LICENSE`/`NOTICE` 与 Gradle 骨架（M0-6），或先做可离线推进的 M0-3 工具 / M0-4 回放接口；B1–B3 仍等用户。

### 2026-12-28 · 架构定型：方案 B（Flutter UI + 纯 Dart 协议层）
- 新增 `devdocs/design/00-ui-stack-decision.md`：对比 A（Flutter + Kotlin 桥接）/ B（纯 Dart 协议 + Flutter）/ C（Kotlin + Compose），拍板 **B**（D11）；约束：`packages/protocol` 纯 Dart 零第三方依赖、`camera_platform` 只做系统胶水、UI 复用 `phonekit`（现位于 `/media/edo/data/git/phonekit`）。
- 同步改型：`IMPLEMENTATION_PLAN.md`（技术选型、模块结构、核心抽象、并发模型、M0–M7、测试命令 `dart test`/`flutter test`、风险 R11–R12、工程约定）、`AGENTS.md`（速览/技术边界/目录/环境/不要做）、`README.md`、`docs/OPEN_SOURCE_APP_PLAN.md`（加历史口径说明）。
- 环境核实：JDK 17（`~/opt/jdk-17`）、Android SDK（`~/android-sdk`）、Gradle 8.9 缓存、Flutter 3.27 / Dart 3.6（`~/flutter`）均在本机，仅不在 PATH；B4 改为「配置环境变量即可」。
- **下一步**：M0-6 剩余（LICENSE/NOTICE + Flutter 工程骨架 + phonekit 接入）或 M0-3/M0-4 离线工具与回放；B1–B3 仍等用户。

### 2026-12-28 · M0-6 主体：Flutter 工程骨架落地
- 新建 `app/`（Flutter App，包名 `fifty_ni_image`，`applicationId`/namespace 暂用 `dev.fiftyni.image`，`minSdk 26` / `targetSdk 35`）：`main.dart`、`app.dart`（接入 phonekit `AppTheme` + `ThemeController` + `L10n`）、`l10n/tables.dart`、`features/connect/connect_page.dart` 占位页（`ThemedAppBar` + `EmptyState`）。
- 新建纯 Dart 包：`packages/protocol`（零运行时依赖）、`packages/protocol_replay`（依赖 protocol）、`packages/device`（依赖 protocol），各带 1 个 `dart test` 冒烟用例。
- 新建本地插件 `camera_platform/`（Kotlin，仅 Android；通道 `dev.fiftyni.image/camera_platform`，只有 `platformVersion` 冒烟方法），`camera_platform/test` 用 mock channel 验证转发。
- 工具链对齐本机已有工程：Gradle 8.9（腾讯镜像 wrapper URL，复用本地缓存）、AGP 8.7.3、Kotlin 2.2.0；`phonekit` 以相对路径 `../../phonekit` 依赖。
- 验证：`dart analyze` + `dart test`（3 个包）通过；`flutter analyze` + `flutter test`（app、plugin）通过（需 `NO_PROXY=localhost,127.0.0.1` 绕开本机代理，否则 flutter_tester WebSocket 失败）；`flutter build apk --debug` 成功（`/media` 为 FUSE，把 `app/build` 临时软链到本地磁盘后 aapt2 打包成功）。
- 新增 `.gitignore` 规则（`.dart_tool/`、`.flutter-plugins*`、`packages/*/pubspec.lock`）。
- **未完成**：`LICENSE`/`NOTICE`（M0-6 剩余）；`tools/`、`docs/spec/` 待后续。
- **下一步**：补 `LICENSE` + `NOTICE` 收尾 M0-6，然后做 M0-3（pcap 工具）或 M0-4（回放引擎）；B1–B3、B5（applicationId 确认）仍等用户。

### 2026-12-28 · M0-6 收尾：LICENSE + NOTICE
- 新增 `LICENSE`（Apache License 2.0 全文）与 `NOTICE`：声明 50ni-image 与 Sony 无关联、名称仅用于识别与互操作，协议实现基于文档化的协议事实、不含 Sony 专有软件/证书/反编译代码。
- 同步 `AGENTS.md`、`README.md` 许可证口径；`PROGRESS.md` 标记 M0-6 **完成**（M0 完成 1/6 任务，里程碑仍进行中，M0-1/2/3/4/5 待做）。
- **下一步**：M0-3（`pcap2fixture.py` + `redact.py`）与 M0-4（回放引擎）可离线推进；B6 抓包手册待写；B1–B3、B5 等用户。

### 2026-12-28 · M0-3：抓包脱敏与 fixture 工具链（工具完成，实测 fixture 待 B3）
- 新增 `tools/`：`pcapio.py`（pcap/pcapng 读写 + 链路层/IPv4/TCP 解析 + TCP 重组）、`ptpip.py`（PTP/IP 分帧、包类型/操作码/响应码/事件码数值表、DeviceInfo 序列号定位）、`redact.py`（等长脱敏：链路 MAC、Init GUID、FriendlyName、DeviceInfo 序列号、文本 MAC/UUID、XML 隐私标签、家目录用户名、`--mask-literal`；输出经典 pcap + 残留校验）、`pcap2fixture.py`（TCP 重组 → PTP/IP 包 → JSONL，写入前校验）、`synth_capture.py`（合成握手抓包，含假 dd.xml 隐私字段）、`test_tools.py`（23 个单测）。
- 文档：`tools/README.md`（用法/脱敏规则/退出码）、`devdocs/design/01-fixture-format.md`（fixture JSONL v1 字段、截断、占位值、兼容性约定，决策 D13）。
- 产出：合成 fixture `packages/protocol_replay/test/fixtures/synthetic_handshake.jsonl`（33 个 PTP/IP 包：cmd 28 / event 5，覆盖 Init 双连接、Probe、SDIO 初始化三步、GetExtDeviceInfo、GetDeviceInfo（跨 TCP 分段）、GetStorageIDs、0xC203 事件与增量属性刷新）。
- 验证：`python3 -m unittest discover -s tools` 23/23 通过；合成抓包 `synth → redact → fixture` 全流程无残留敏感字段（`redact.py` 报告 `guid=2, friendly_name=2, serial=1, mac_text=1, uuid_text=1, xml_tag=4, home_path=1, l2_mac=90`）；`pcap2fixture.py` 对未脱敏抓包返回退出码 2 并拒绝写出。
- 未完成：3 个实测 fixture（等 M0-2/B3 抓包）；B6 抓包手册仍待写。
- **下一步**：M0-4 回放引擎（消费 fixture 格式 v1，用 `synthetic_handshake.jsonl` 写 1 个握手回放 `dart test`）；B6 抓包手册；B1–B3、B5 仍等用户。

### 2026-12-29 · M0-4：回放引擎与完整握手回放
- `packages/protocol`：新增 `src/transport/transport.dart` 的 `Transport` 接口（`connect` / `send` / `incoming` / `close`，纯 Dart、零依赖），`protocol.dart` 导出；`protocol` 冒烟测试仍通过。
- `packages/protocol_replay`：`Fixture`/`FixturePacket`/`FixtureHeader`（JSONL v1 解析与结构校验，保留未知字段，`toWireBytes()` 复原 8 字节头）、`PtpIpFrameDecoder`（拆包/粘包）、`ReplayCamera`（全局 `seq` 游标、语义匹配、s2c 突发与跨通道事件、`isExhausted`）、`ReplayTransport`（实现 `Transport`）、错误类型（`FixtureFormatException`/`ReplayException`/`ReplayMismatchException`）。
- 设计文档：`devdocs/design/02-replay-engine.md`（语义、匹配规则、截断策略、用法、局限，决策 D14）；`01-fixture-format.md` 增加回放引擎引用。
- 测试：`test/fixture_test.dart`（3）、`test/replay_handshake_test.dart`（5：完整握手回放、跨 `send` 拆帧、乱序报错、错误 opCode 报错、截断包报错）、`test/protocol_replay_test.dart`（1）；`dart test` 9/9 通过，`dart analyze` 无问题；`packages/protocol`、`packages/device` 的 analyze/test 也通过。
- 验证要点：用 `synthetic_handshake.jsonl`（33 包，cmd 28 / event 5）完整重放握手——Init 命令/事件双连接、Probe、SDIO_OpenSession、SDIO_Connect×3、GetExtDeviceInfo（16B）、GetDeviceInfo（137B 跨 Data/EndData 重组，含 `ILCE-7C` 与 `2.02`）、GetStorageIDs、`0xC203` 事件（在 GetStorageIDs 响应后、下一条请求前到达 event 通道）、GetAllExtDevicePropInfo；全部 33 包消费完 `camera.isExhausted == true`，响应字节与 fixture `s2c` 完全一致。
- 未完成：3 个实测 fixture（等 B3 抓包）；B6 抓包手册；B1/B2/B5 仍等用户。
- **下一步**：B6 抓包手册（解除 B3 前置），或 `docs/spec/` 协议规格脱敏改写；M1 可基于 `Transport` 先做包头编解码（M1-1）。

### 2026-12-29 · 对外协议规格 `docs/spec/` + B6 抓包手册 + 真机安装验证
- `docs/spec/`（D15）：从外部只读报告脱敏改写 8 篇对外协议规格——`README.md`（依据/约定/索引）、`01-framing-and-connection.md`（发现、双 TCP、8B 包头、14 包类型）、`02-handshake-and-initialization.md`（握手、Probe、GUID 配对、SDIO 初始化、重试）、`03-transactions-and-events.md`（事务三阶段、超时、响应码表、事件接收）、`04-operations.md`（标准 PTP/SDIO 操作码、对象属性操作、特殊句柄）、`05-device-properties.md`（0x9209 数据集格式、类型/格式枚举、关键属性码）、`06-events-and-controls.md`（事件码、0x9207 载荷规则、31 控制码）、`07-liveview-and-media.md`（HTTP/PTP LiveView、PostView、卡内浏览、设置文件、辅助接口与数据集）；去除内部类名、源码位置与业务内部细节，不确定项标「待实测」。同步 `docs/README.md`、根 `README.md`、`devdocs/README.md`、`AGENTS.md`、`devdocs/IMPLEMENTATION_PLAN.md` §10。
- B6 手册：新增 `devdocs/capture-manual.md`——组网（笔记本热点 + 相机访问点连接）、三段抓包（`01_handshake` / `02_shoot` / `03_download`）命令与操作、脱敏→fixture 命令、4 项实机验证（B2）记录格式、回填清单、常见问题、命令速查。
- 真机安装（M0-6 验证）：在 `/tmp/50ni-build`（仓库副本 + `phonekit` 兄弟软链）用 `LD_PRELOAD` 时间戳 shim 绕过本机 `futimes*`/`futimens` EPERM 限制，`flutter build apk --debug` 成功（192 MB debug APK）；`adb install -r` 到 GIA-AN00（Android 12 / SDK 31 / arm64）成功，`am start` 后进程存活、`MainActivity` 为前台 Resumed、Flutter 引擎连接、无崩溃日志；手机当时处于息屏锁屏，截图全黑，UI 目视待解锁后确认。观察：启动日志出现 `GeolocatorLocationService` 前台服务（`phonekit` 的 geolocator 依赖带入，M2 接入时需评估精简或权限处理，关联 R12）。
- 验证：文档相对链接检查无死链；`python3 -m unittest discover -s tools` 23/23 通过（未改代码）。
- 未完成/等待：B1（固件版本）、B2（4 项实机验证）、B3（3 组实测抓包）等用户按 `devdocs/capture-manual.md` 执行后回填；B5（`applicationId` 最终确认，暂用 `dev.fiftyni.image`）。
- **下一步**：用户按手册抓包并回填 → `redact`/`pcap2fixture` 产出 3 个实测 fixture → 基于回放开 M1-1（包头与包类型编解码）；期间可继续离线推进 `packages/protocol` 的 M1 基础编解码。

### 2026-12-29 · 手机直连相机实测：B1 固件 2.03 + 设备描述发现
- 组网：手机（GIA-AN00）连相机自带热点 `DIRECT-auE1:ILCE-7C`，手机 `192.168.0.7/16`，相机 `192.168.122.1`（ARP 可达、ping 通）；手机 curl 访问 `64321/tcp` 返回 `200 OK`，`15740/tcp` TCP 可建立连接。
- B1 回填：`X_FirmwareVersion=2.03`（`docs/A7C_CAPABILITY.md` §1 已更新）。同次读到 `X_PTP_Versions=3.00`、`X_ServerType=Control with Smartphone`、`X_PTP_PairingNecessity=Unnecessary`（参考机 2.02 为 `Necessary`）；`dd.xml` 含 `X_ScalarWebAPI_LiveView_URL`（本次端口 60152）。→ 已同步修正 `docs/spec/01`、`docs/spec/02` §4 与 `docs/A7C_CAPABILITY.md` §1/§5：注明 2.03 实测 `Unnecessary`，随机 GUID 能否免配对仍待 B2 #1 发包验证。
- 状态：手机仍开着移动数据，系统「WLAN 无互联网连接」弹窗未确认（需选「保持连接」）；未安装 Imaging Edge Mobile，B2 余下三项待做；B3 抓包未开始（本次为相机自建 AP 直连，无法抓空口）。
- **下一步**：用户确认「保持连接」、关移动数据并装官方 App 完成 B2 #1 观察；或直接做 M1 探测屏用随机 GUID 实测 15740 握手；B3 仍需按 `devdocs/capture-manual.md` 用笔记本热点抓。

### 2026-12-29 · M1-1 协议包编解码 + 探针屏：本机 2.03 真机握手全通（随机 GUID 免配对）
- 代码：`packages/protocol` 新增 `packet/frame.dart`（8B 包头、`PtpIpFrameDecoder` 拆包/粘包、边界校验）、`packet/packets.dart`（InitCommandRequest/Ack、InitEventRequest、InitFail、OperationRequest/Response（兼容带/不带 dataPhase 两种布局）、StartData/Data/EndData、Ptp 字符串/数组编解码）、`transport/socket_transport.dart`（`dart:io` TCP 实现 `Transport`）、`session/probe.dart`（`HandshakeProbe`：Init 双通道 → OpenSession(1) → SDIO_Connect 1/2 → SDIO_GetExtDeviceInfo(300) → SDIO_Connect 3；自动应答 ProbeRequest、超时与错误日志）；`protocol.dart` 导出。`protocol` 单测 14 个（帧编解码、各载荷、探针成功/InitFail/ProbeRequest/拆包/超时）。
- App：`connect_page.dart` 改为探测屏（自动对 `192.168.122.1:15740` 发起握手，展示状态/日志/重新探测，`debugPrint` 加 `[probe]` 前缀便于 `adb logcat`）；`AndroidManifest` 主清单加 `INTERNET` 权限；文案表与组件测试同步（`FiftyNiApp(probeOnStart: false)` 供测试）。
- **真机实测（GIA-AN00 Android 12，手机连相机热点 `DIRECT-auE1:ILCE-7C`，相机 192.168.122.1，固件 2.03）**：随机 GUID `InitCommandRequest` → 立即 `InitCommandAck`（conn 随机、`ILCE-7C`、ver 0x00010000）→ 事件通道 `InitEventAck` → `OpenSession(1)` `0x2001` → `SDIO_Connect(1)` OK + DataIn 8B → `SDIO_Connect(2)` OK + DataIn 8B → `SDIO_GetExtDeviceInfo(300)` OK + DataIn **260B** → `SDIO_Connect(3)` OK + DataIn 8B，全程约 17ms，无弹窗确认。
- 新发现：① 本机 2.03 免配对（R1 解除；与参考机 2.02 `Necessary` 不同）；② 跳过 `GetExtDeviceInfo(300)` 直接 `SDIO_Connect(3)` 返回 `0xA101`（顺序不满足），按序调用即 `0x2001`；③ `OperationResponse` 实测为无 dataPhase 的短布局（`u16 code + u32 tid`），与 `docs/spec` 一致。已回填 `docs/A7C_CAPABILITY.md` §1/§5、`docs/spec/01/02/03`。
- 验证：`dart analyze`/`dart test`（protocol 14）、`flutter analyze`/`flutter test`（app 1）全绿；APK 构建（`/tmp/50ni-build` + `LD_PRELOAD` shim）并 `adb install -r` 成功；logcat 证据见上。手机处于息屏，UI 截图待解锁确认。
- 未完成：B2 ②卡内枚举 / ③删除 / ④录像键、B3 三组抓包（仍需用户按手册执行）；M1-2 事务引擎、M1-3.. 属性/事件。
- **下一步**：继续 M1-2 事务层（统一请求/响应/数据三阶段，替换探针里的临时 `_transact`）与 `GetDeviceInfo`/`SDIO_GetAllExtDevicePropInfo` 拉 139 项属性；或用户按手册完成 B3 抓包产出实测 fixture。

### 2026-12-29 · M1-2 事务引擎（`TransactionEngine`）+ 探针改用事务层并真机复测
- 新增 `packages/protocol/lib/src/transport/frame_channel.dart`：`FrameChannel`（`Transport` 之上做分帧队列、带 deadline 的 `next()`、自动应答 `ProbeRequest`、关闭/异常语义），探针的临时 `_Channel` 删除。
- 新增 `packages/protocol/lib/src/transaction/transaction_engine.dart`：`TransactionEngine`/`TransactionResult`/`TransactionException`（`timeout`/`connectionClosed`/`transport`/`protocol`）。能力：tid 从 1 单调递增（回绕保护）；事务串行排队；NoData/DataIn（`StartData`+`Data`*+`EndData` 重组、进度回调、长度校验 `0x2007`）/DataOut（单条 `StartData`+`EndData`）；`tid` 错配按 `0x2004`；超时映射 `0x2017` 且仅 `idempotent: true` 重试（新 tid、可配重试次数/间隔）；非 OK 响应按正常 `TransactionResult` 返回；`onLog` 诊断回调；`sendFrame`/`nextFrame` 供握手阶段使用。
- `HandshakeProbe` 重构：命令通道改用 `TransactionEngine`（Init 帧走 `sendFrame/nextFrame`，`OpenSession` 与 SDIO 各步改走 `execute`，非 OK 结果转 `ProbeException`），事件通道改用 `FrameChannel`；日志格式保持可读（含步骤标签）。
- 测试：新增 `test/transaction_engine_test.dart` 12 个（tid 递增、DataIn 多片重组与进度、非 OK 结果、DataOut 帧序列、并发串行化、幂等重试、非幂等不重试、超时码 `0x2017` 且后续事务可用、tid 错配 `0x2004`、长度不一致 `0x2007`、事务中应答 ProbeRequest、对端断连）；`protocol` 26 个全绿，`dart analyze` 无问题；全仓库回归：replay 9、device 1、app 1、plugin 1、Python 23 全绿。
- 真机复测（GIA-AN00 仍连 `DIRECT-auE1:ILCE-7C`）：重装 debug APK 后探测屏经 `TransactionEngine` 重跑握手，`OpenSession(1)` → `SDIO_Connect(1/2)` → `SDIO_GetExtDeviceInfo(300)`（260B）→ `SDIO_Connect(3)` 全部 `0x2001 OK`，日志与重构前一致。
- 未完成：B2 ②卡内枚举 / ③删除 / ④录像键、B3 抓包；M1-3 事件通道/Handshake 封装、M1-4 会话状态机、M1-5 属性数据集、M1-6 GUID 持久化。
- **下一步**：M1-3（`session/Handshake` 复用 `TransactionEngine` + `event/EventChannel` 收 `0xC203` 等事件）或 M1-4 初始化状态机（`SDIO_Connect` 后拉 `GetDeviceInfo`/`SDIO_GetAllExtDevicePropInfo`，探测屏打印设备信息与属性表）。

### 2026-12-29 · M1-3 握手/事件通道 + M1-4 会话状态机，真机会话全流程与 `GetDeviceInfo` 解析通过
- `event/event_channel.dart`：`EventCode`/`eventCodeName`、`CameraEvent`（`u16 code + u32 tid + u32[0..3] params` 编解码，>3 参数报格式错）、`EventChannel`（`connect(connectionNumber)` 完成 `InitEventRequest/Ack` 后后台泵帧：`Event` 解码进广播流、`ProbeRequest` 自动应答并回调查、连接关闭/异常时结束流并暴露 `closed`）；`FrameChannel.close()` 补唤醒等待者。
- `session/handshake.dart`：`Handshake`（命令通道 `InitCommandRequest/Ack` + `InitFailException` 分支 + 事件通道初始化，失败统一关闭两条链路，返回 `HandshakeResult`）、`generateGuid()`、`HandshakeException(stage, message)`。
- `session/camera_session.dart`：`CameraSession` 状态机（`SessionState` 流 + `SessionInfo`/`SessionException(stage, code)`）；`SessionMode.ptp` → `OpenSession(1)`、`remoteControl`/`contentsTransfer` → `SDIO_OpenSession(1,0/1,1)`；固定顺序 `SDIO_Connect 1/2 → SDIO_GetExtDeviceInfo(300) → SDIO_Connect 3`；可选 `GetDeviceInfo(0x1001)`（失败/解析失败非致命）；事件转发 `session.events`；`close()` 先尽力 `CloseSession` 再关事件/命令链路。
- `packet/device_info.dart`：标准 PTP `DeviceInfo` 数据集编解码；`ByteReader/ByteWriter` 补 `u8`、PTP 字符串（`u8` 单元数 + UTF-16LE）、`u16Array`（`u32` 计数）；`OperationCode` 补 `getDeviceInfo`、`SdioOperationCode` 补 `sdioGetAllExtDevicePropInfo`。
- `session/probe.dart`：`HandshakeProbe` 改为 `CameraSession` 适配层，返回 `ProbeReport` 增加 `deviceModel`/`deviceVersion`，日志格式与既有字段保持兼容。
- 测试：`protocol` 47 个全绿（新增 `event_channel_test.dart` 8、`camera_session_test.dart` 9，扩充 `probe_test.dart` 的 `DeviceInfo`/状态机/降级用例，共享 `test/support/fake_camera.dart` 内存相机）；全仓库回归：replay 9、device 1、app 1、plugin 1、Python 23。
- **真机实测（GIA-AN00 仍连 `DIRECT-auE1:ILCE-7C`，固件 2.03）**：探测屏经 `CameraSession` 跑完整会话——随机 GUID 握手 → 事件通道 `InitEventAck` → `OpenSession` → `SDIO_Connect 1/2` → `GetExtDeviceInfo(300)` 返回 260B → `SDIO_Connect 3` → `GetDeviceInfo` 返回 **303B**，解码 `Sony Corporation ILCE-7C 固件=2.03 操作=31 事件=15 属性=0`；初始化期间事件通道实际收到 `0xC203 SDIE_ObjectPropChanged tid=0xFFFFFFFF params=[0]`。→ 回填 `docs/spec/02/04/06` 与 `docs/A7C_CAPABILITY.md`（标准 `devicePropertiesSupported` 为 0，确认属性全部走 SDIO 扩展 `0x9209`；主动事件 tid 为 `0xFFFFFFFF`）。
- 未完成：B2 ②卡内枚举 / ③删除 / ④录像键、B3 抓包；M1-5 属性数据集与 139 属性表、M1-6 GUID 持久化；M1 验收口径「真机打印 139 项属性」待 M1-5。
- **下一步**：M1-5 属性数据集编解码（`SDIO_GetAllExtDevicePropInfo [0]`）+ 139 属性表与能力探测，探测屏接入 `GetAllExtDevicePropInfo` 真机打印。

### 2026-12-29 · M1-5 属性数据集编解码 + 139 项属性表 + 能力探测（离线单测，真机属性打印待验证）
- `packages/protocol/lib/src/model/device_property_code.dart`：`DevicePropCode` 139 个常量、`DevicePropertyDescriptor`、`devicePropertyTable`（按码排序 139 行 = `0x0000 Undefined` 占位 + 138 个具体属性）、`devicePropertyDescriptor`/`devicePropertyName`/`isKnownDeviceProperty`。
- `packages/protocol/lib/src/sdio/property_codec.dart`：
  - 枚举 `PropertyDataType`（0..10 标量、`0x4001..0x400A` 数组、`0xFFFF STR`，含宽度/符号/元素类型）、`PropertyGetSet`（Get/GetSet/Undefined）、`PropertyEnableStatus`（False/True/DispOnly/Undefined）、`PropertyFormFlag`（0/1/2/3/4/5/6/254/255）、约束模型 `PropertyRange`/`PropertyEnumeration`；
  - `DevicePropertyRecord` 编解码（`u16 code + u16 dataType + u8 getSet + u8 isEnable + default + current + u8 formFlag + 约束载荷`；`isWritable`、`currentInt`/`currentString`、`describe()`）；
  - `DevicePropertyCodec`：`decode`/`encode` 整个 `0x9209` 数据集（顺序拼接、无总计数）、`decodeSingleValue`/`encodeSingleValue` 用于 `0x9205`；
  - 值语义：INT8..UINT32→`int`，INT64/UINT64/INT128/UINT128→`BigInt`，STR→PTPString，数组→`u32` 数量 + 元素 `List<Object>`；非法类型/越界/截断/计数溢出抛 `ProtocolFormatException`；`FormFlag` 3..6/254/255 保留标志字节、无载荷（待实测）；
  - `DevicePropertySet` 有序缓存（按码索引、`writableCount`、`intValue`/`stringValue`、`merge`/`mergeEncoded`/`clear`）。
- 会话与探测屏：`CameraSession` 新增 `fetchProperties`（默认 true），初始化在 `GetDeviceInfo` 后调用 `SDIO_GetAllExtDevicePropInfo [0]`，失败/解析失败非致命并记日志；`SessionInfo.properties` 与 `session.properties` 暴露缓存；新增 `refreshProperties({changesOnly=true})`（`[1]` 默认 / `[0]` 全量，返回合并条数）；`ProbeReport` 增加 `propertyCount`/`writablePropertyCount`，`HandshakeProbe` 在日志中逐条打印属性 `describe()`。
- `packages/device`：`CameraCapabilities`（操作/事件/属性集合，`supportsProperty`/`isPropertyWritable`/`missingTableProperties`，由属性存在性推导 `supportsLiveView`/`supportsStillCapture`/`supportsMovieRecording`/`supportsContentsTransfer`，`toJson`）与 `A7cProfile`（`matches('ILCE-7C')`、139 行表、`capabilities(SessionInfo)`、`describe`）。
- 测试：protocol 68 全绿（新增 `test/property_codec_test.dart` 17 个；`camera_session_test.dart` 增 4 个：属性加载与增量/全量刷新、拉取失败非致命、畸形数据集非致命、未就绪刷新报错；`fake_camera.dart` 补 `0x9209` 响应；`probe_test.dart` 断言属性日志/计数）；device 5 全绿；全仓库回归：replay 9、app 1、plugin 1、Python 23，`dart analyze`/`flutter analyze` 无问题。
- 未做/待验证：当前未连真相机，**未做 M1-5 真机属性表验证**；M1 验收「真机探测屏打印 139 项属性」待用户重新把手机连到相机热点后打开探测屏，查看 `属性表：N 项（可写 M，DataIn ...B）` 与逐条记录；若真机实际条数非 139 或 `FormFlag`/尾部字段与规范不同，按实测输出补 fixture/调整编解码。M1-6 GUID 持久化、B2 余三项、B3 抓包仍未做。
- **下一步**：用户真机验证 M1-5（属性表条数/日志）；随后 M1-6 GUID 持久化与首次配对引导；或按 `devdocs/capture-manual.md` 完成 B3 抓包。

### 2026-12-29 · M1-6 GUID 持久化 + 配对引导（离线单测 + 真机重启验证）
- `packages/protocol/lib/src/session/guid_store.dart`：`GuidStore` 接口（`read`/`write`/`delete`）、`MemoryGuidStore`、`parseGuidHex`（支持大小写/连字符/花括号/`0x`）、`maskGuidHex`/`maskGuid`（仅留前 4…后 4 位，日志不打印完整 GUID）。
- `packages/protocol/lib/src/session/pairing.dart`：
  - `PairingIdentity`（`resolve()` 首次生成并持久化、损坏重建、`reset()`、`clear()`；可注入 `GuidGenerator`）、`PairingNecessity`/`parsePairingNecessity`（读 `X_PTP_PairingNecessity` 语义）；
  - `PairingGuidance.forInitFail(reason)` 给出中文引导步骤（reason 0 配对确认、1 相机忙、其它通用），`PairingRequiredException` 携带 GUID/reason/guidance；
  - `Pairing`：`resolveIdentity()` 先落盘再握手；`connect()` 返回 `PairingConnection`（session/info/guid/guidCreated）；`InitFail reason=1/2` 按 `busyRetries`/`retryDelay` 沿用同一 GUID 重试；`reason=0` 或重试耗尽抛 `PairingRequiredException`，**不自动换 GUID**；`resetGuid()` 仅用户主动调用。
- `session/handshake.dart`：日志改为 `guid=xxxx…xxxx` 掩码；`session/probe.dart`：`HandshakeProbe` 接入 `Pairing`/`GuidStore`（可选 `guid`/`guidStore`/`resetGuid`/`generator`/`busyRetries`），日志输出「本机 GUID xxxx…xxxx（首次生成并已保存/已保存，复用）」，`ProbeReport` 增加 `initiatorGuidMasked`/`guidCreated`/`guidance`/`pairingSteps`。
- 平台与 App：`camera_platform` 插件新增 `readGuid`/`writeGuid`/`clearGuid`（`SharedPreferences` 文件 `fifty_ni_image`，key `initiator_guid`，写入前校验 32 位 hex）；Dart 侧 `CameraPlatform.readGuid/writeGuid/clearGuid`；App `lib/services/guid_store.dart` 的 `CameraPlatformGuidStore` 实现 `GuidStore`（通道缺失/异常降级为空读/忽略写入）；`ConnectPage` 默认使用该存储，显示掩码 GUID 行与配对引导卡片（`report.guidance`），文案表补 `本机 GUID`/`首次生成并已保存`/`已保存`。
- 测试：`protocol` 84 全绿（新增 `test/pairing_test.dart` 16 个：hex 解析/掩码、存储拷贝与校验、首次创建/重启复用/损坏重建/重置、生成器校验、引导文案与必要性解析、连接持久化与重连复用、`InitFail reason=0` 引导+同 GUID 重试成功、busy 重试成功/耗尽、探测屏掩码日志与引导）；`fake_camera.dart` 增 `initGuids`/`initRequests`/`busyRejections`/`acceptedGuids`；`app` 测试 5 个（新增 `test/guid_store_test.dart` 4 个：通道读写删、非法值忽略、通道缺失降级、writeGuid 参数）；`camera_platform` 测试 2 个（GUID 通道转发）。全仓库回归：Dart 105 + Python 23 全绿，`dart analyze`/`flutter analyze` 无问题。
- **真机验证（GIA-AN00 Android 12，手机当前连 JH5、未连相机热点）**：重新构建安装 debug APK；`pm clear` 后首次启动界面日志「本机 GUID 9394…e776（首次生成并已保存）」，`run-as dev.fiftyni.image cat shared_prefs/fifty_ni_image.xml` 可见 `initiator_guid=9394…e776`（完整值不落文档）；`am force-stop` 后重启，logcat `[probe] 本机 GUID 9394…e776（已保存，复用）`，prefs 未变。未连相机，故「持久化 GUID 对相机完成握手」与 M1-5 真机属性表打印一起留待手机连回相机热点时验证。
- 未完成：B2 ②卡内枚举 / ③删除 / ④录像键、B3 抓包（等用户）；M1 真机属性表验证（等用户把手机连回相机热点）。
- **下一步**：用户手机连回相机热点后打开探测屏，验证同一持久 GUID 完成握手 + 属性表条数/逐条日志；之后 M2 连接体验（自动发现、`Pairing` 接入正式连接流程）。

### 2026-12-29 · M1 收尾：真机 2.03 持久 GUID 握手 + 属性表实测（97 项，补 8 字节头），M1 完成
- 真机（GIA-AN00 连回 `DIRECT-auE1:ILCE-7C`，`192.168.0.7` → 相机 `192.168.122.1`）：重启 App 探测屏，持久 GUID `9394…e776`（「已保存，复用」）直接 `InitCommandAck`（`ILCE-7C`），`OpenSession(1)` → `SDIO_Connect 1/2` → `SDIO_GetExtDeviceInfo(300)`（260B）→ `SDIO_Connect 3` → `GetDeviceInfo`（303B，Sony Corporation ILCE-7C 固件 2.03 操作 31 事件 15）全部 `0x2001`，事件通道收到 `0xC203 tid=0xFFFFFFFF params=[0]`。
- 首次真机 `0x9209 [0]` 返回 3626B，旧解码报 `property record at byte 0: property 0x61 default value has data type Undefined`：抓取原始 payload 发现 **8 字节头**：`u32 recordCount=97` + `u32 reserved=0`，随后正好 97 条记录解析到末尾。→ `DevicePropertyCodec.decode` 校验头（<8B 报 `shorter than header`，条数不符报 `declares N records, decoded M`），`encode` 写头；`tools/synth_capture.py` 与重生成的 `synthetic_handshake.jsonl`、`replay_handshake_test.dart` 同步；`docs/spec/05` 更新（外部报告「无总计数」标注与实测不符）。
- 真机属性集：97 项 = 参考表命中 81 + 表外 16（`0xD268/0xD269/0xD26B–0xD270/0xD279–0xD280`，显示 `Unknown(0x....)`）；`GetSet=1` 48 项、启用且可写 31 项；`FormFlag` 仅见 `0/1/2`（无 3–6/254/255，相关载荷仍待实测）；关键值：LiveView Status=1、LiveView URL=`http://192.168.122.1:60152/liveviewstream?...`、Movie Recording State=0(DispOnly)、Still Capture Mode=1、ISO=16777215、F-Number=280、Battery Level=6、Battery Remaining=69。脱敏（LiveView URL 查询串替换为等长 `x`）存入 `packages/protocol/test/fixtures/a7c_2.03_properties.bin` 作 golden。
- 复测：重建 debug APK 安装，logcat `属性表：97 项（可写 31，DataIn 3626B）` + 97 行逐条 `0x.... 名称 = 值 [类型, GetSet, 启用, 约束]` + `握手完成`；无解析失败。
- 测试：`protocol` 87 全绿（`property_codec_test.dart` 增 3：头过短、条数不符、真机 3626B/97 项 golden 含逐项断言与重编码字节一致）；`protocol_replay` 9（回放断言更新为头 `[2,0]` + 30B payload）；`device` 5；`flutter analyze`/`flutter test`（app 5、plugin 2）；`python3 -m unittest discover -s tools` 23。
- 未完成：B2 ②卡内枚举 / ③删除 / ④录像键、B3 三组抓包（等用户）；`0x9209 [1]` 增量刷新实际报文（待相机推属性变化事件时验证）；表外 16 码的官方名称未找到（保留 `Unknown`）。
- **下一步**：M2 连接体验（网络底座 `requestNetwork`/`bindProcessToNetwork` + 权限流 + 连接页发现/手动 IP/配对引导/重连）；B2 ②③④ 可复用探测屏/新调试入口在真机上做。

### 2026-12-29 · B2 ②③④ 与 `0x9209 [1]` 真机实验（未闭环，代码未提交）+ 交接文档
- 真机（GIA-AN00，连 `DIRECT-auE1:ILCE-7C`，相机 `192.168.122.1`）7 轮诊断（日志 `/tmp/diag1..7.log`）：
  - `0x9209 [1]` 初始 `0x2001 OK`，DataIn **2805B** = 8B 头（`recordCount=89, reserved=0`）+ 89 条，解析耗尽；无变化时返回 **8B**（`recordCount=0`）。→ 确认 `[1]` 与 `[0]` 同带 8 字节头，仅返回变化项；`docs/spec/05` 已回填。
  - `SDIO_SetContentsTransferMode(2,1,0)`（`selectType=2`）`0x2001 OK` → 收到 `0xC203`、`0x9209 [1]` 返回 1 条、`0xD295 ContentsTransferEnableStatus` 0→1；关闭 `(2,0,0)` 也 OK。但 `GetStorageIDs(0x1004)`、`GetObjectHandles(0x1007)`（storage 试 `0`/`0x80000001`/`0x00010001`）、`GetNumObjects(0x1006)` 全部 `0x2013 StoreNotAvailable`；`DeleteObject(0x100B, 0xFFFFFFFF)` 探测超时 `0x2017`。
  - `SDIO_ControlDevice(0x9207)` + `MovieRecButton(0xD2C8)`（DataOut u16 LE `1=Up/2=Down`，试了 Down+Up、Down×3、按住 4s、Up 预释放→Down→Up 等）全部 `0x2001 OK`，但 `MovieRecordingState(0xD21D)` 始终 0、`[1]` 恒 0 条、无新事件（diag2 曾见初始值 3）；疑与相机档位/模式有关，待用户确认相机屏幕。
- 未提交工作区（基线 `56842a9`）：`packets.dart` 新操作码/控制码、`object_info.dart`（`PtpObjectInfo`）、`camera_session.dart` 新会话 API（`executeRaw`/`getStorageIds`/`getObjectHandles`/`getObjectInfo`/`deleteObject`/`controlDevice`/`setContentsTransferMode`）、`diagnostics.dart`（`CameraDiagnostics` 实验套件，`_contentsTransferBody` 暂未被 `runAll` 调用）、`probe.dart` 增 `runExperiments`（默认 false）、`connect_page.dart` 临时 `runExperiments: true`。仅 `protocol` 的 `dart analyze` + 原有 87 单测通过；新 API 无单测、`FakeCamera` 未同步、`app` 等未回归。**当前手机上的 debug APK 开着自动实验，清理后需重装**。
- 交接：新增 [devdocs/HANDOFF.md](HANDOFF.md)（现状、脏工作区说明、实验记录、下一步建议、环境命令、红线）；`devdocs/README.md` 索引已加。
- **下一步**：按 HANDOFF §4 先清理未提交代码并补测/回归/提交（关掉自动实验）；再请用户确认相机模式后继续 B2 ②③④，或先开 M2 连接体验；B3 抓包仍等用户。

### 2026-12-29 · 清理真机诊断实验代码：补对象/控制 API 单测 + 断言 8B 头，全仓库回归
- 清理：`app/lib/features/connect/connect_page.dart` 去掉临时写死的 `runExperiments: true`（恢复默认 false，常规连接不触发实验/删除）；`CameraDiagnostics` 去掉 `unused_element`，内容传输实验收为公开 `runContentsTransferExperiment` 并由 `runAll` 受 `runContentsTransfer`（默认 false）控制；`enumerateObjects` 的容错模式切换改为实测有效的 `selectType=2`；移除 `DeleteObject(0xFFFFFFFF)` 探测；录像键实验去掉未用参数；采样间隔/轮询间隔可注入（测试用毫秒级）。
- 代码补齐：`PtpObjectInfo.encode()`（与 `decode` 互逆）；`FakeCamera` 支持 `GetStorageIDs`/`GetObjectHandles`/`GetObjectInfo`/`DeleteObject`、`SDIO_ControlDevice` DataOut（`StartData`+`EndData` 缓存并记录 `ControlCall`）、`SDIO_SetContentsTransferMode` 参数记录与对象删除模拟。
- 测试：新增 `object_info_test.dart` 3 个（全字段往返、格式名与尾随字节、截断抛错）、`diagnostics_test.dart` 8 个（`[1]` 8B 头解析合并、空结果 8B 零条、短包、条数不符、`runAll` A/C/R 与按键 DataOut、关闭内容传输开关、枚举+仅删最近对象、旧对象不删）、`camera_session_test.dart` 增 6 个（`executeRaw` 未就绪、存储/句柄列表与错误映射、`GetObjectInfo` 解码/无效句柄/畸形载荷、`DeleteObject`、`controlDevice` 宽度 1/2/4 LE、`SetContentsTransferMode` 参数）。`protocol` 104/104 全绿，`dart analyze` 无问题。
- 回归：`protocol_replay` 9、`device` 5、`app` 5（`flutter analyze` 无问题）、`camera_platform` 2（`flutter analyze` 无问题）、Python `tools` 23，全部通过。
- 文档：`docs/spec/05` 保留 `[1]` 8B 头实测回填；`PROGRESS.md` 增 D21、更新指标与状态；`HANDOFF.md` 标注现场已清理（手机上的旧实验 APK 需重装常规包）。
- **下一步**：B2 ②③④ 仍未闭环，等用户确认相机档位/模式后按 HANDOFF §4 继续；B3 抓包等用户；离线可开 M2 连接体验。

### 2026-12-29 · 外部参考项目调研：SonyCompanion / a7c_custom_lut / a7c-lut-studio
- 来源：用户提供三个公开 GitHub 参考项目；只读克隆/下载到 `/tmp/ref-projects/`（不入库），阅读其文档与协议/客户端源码（SC 的 `docs/PROTOCOLS_AND_HARDWARE.md`、`docs/ARCHITECTURE.md`、`core/ptp`/`core/ble`/`app` 关键文件；ACL 的 `phonelink/IMPLEMENTATION.md`、`API.md`、`PATCH_PATH.md`、`BT_TRIGGER_PLAN.md`、根 `README.md`；ALS 的 `README.md`、`AI_DEPLOY.md`、`NOTICE.md`、`dlna.js`、`camera_link.js`、`SonyBleWake.java`）。三者均 GPL-3.0（ALS 的 `NOTICE.md` 另提到 `kalicyh/ImagingEdge-Next` MIT）。
- 新增 `docs/REFERENCE_PROJECTS.md`：三个项目的内容概要、许可红线（不拷代码、不采用机身模组/固件补丁/LUT 渲染）、可借鉴点与目标阶段、逐项综合评估表、5 条待 A7C 实测核实项。
- 新增 `devdocs/design/03-external-reference-notes.md`：20 条协议事实的来源（项目+文件）、核实状态（6700 实测 / A7C 实测 / 待 A7C 实测）与对本项目影响（依据留痕，满足 `AGENTS.md`）。
- 同步协议与能力文档（均标注「依据 + 待 A7C 实测」）：`docs/spec/04-operations.md` 补 `0x923B`–`0x923E`（RemoteTransfer，依据 SonyCompanion 6700 实测）；`docs/spec/07-liveview-and-media.md` 增 §3.1 RemoteTransfer、§3.2 DLNA 64321 只读通道（A7C 2.03 第三方实测）；`docs/A7C_CAPABILITY.md` 补 §1.2 操作码列表待核对、§1.4 待核实项（RemoteTransfer、DLNA 只读、BLE 无 `CC08`）、§2 互斥补充、§5 新增第 5–8 条核实项（含录像键排查方向：`0x500E` 档位、`0xD21D` 为 `Range 0..2 / DispOnly`、`0xD21F` 在 A7C 是 FELock）。
- 文档索引：`docs/README.md`、`devdocs/README.md`、根 `README.md`、`AGENTS.md` §7.1/§9 同步；`PROGRESS.md` 增 D22、更新 §3 B2、§5 R2、指标与状态。
- 核心结论：最有价值的一条是 **RemoteTransfer `0x923B`–`0x923E`**（不锁相机、4MB 分片、Thumbnail/大图预览），但 **A7C 是否支持待核实 `GetDeviceInfo` 31 个操作码**；A7C 的 BLE 无 `CC08`，纯客户端无法 BLE 唤起热点；DLNA 64321 只作只读备选（无模组拿不到 RAW）；M2 可吸收网络绑定/发现/扫码，M5 可吸收缓存与流式落盘做法。
- 验证：仅文档变更，未改代码；本次未跑测试（无代码变更，全仓库测试状态同上条：Dart 125 + Python 23 全绿）；文档相对链接自检通过。
- **下一步**：B2 ② 先请用户核实 `GetDeviceInfo` 操作码列表（是否含 `0x923B`–`0x923E`）与录像键时的相机档位/`0x500E`；B3 抓包仍等用户；离线可开 M2（网络底座可参考 SC 的 `WifiNetworkSpecifier` + `socketFactory` 绑定与 SSDP 发现）。

### 2026-12-29 · 参考项目作者与致谢名单补记
- `docs/REFERENCE_PROJECTS.md` 三项目各补「作者 + README/NOTICE 致敬作者」，新增 §5 作者与致敬汇总表（原 §5 使用规则改为 §6）。
- 根 `README.md` 新增「参考项目与致谢」表：三位作者（Zephyr/`Zephyr73`、edwardvon、Evan/`chanhf`）与其 README/NOTICE 致谢的作者（Vereș Deni-Alex；dino2048、751K、ma1co；edwardvon、kalicyh、Zephyr73、nolan2628、HYPOXIC、王总、郑星星儿、cmsang 与 a7c 交流群开发者们，以及 NOTICE 另致谢的 4 个社区项目），并注明仅转记、无隶属/背书关系。
- `devdocs/design/03-external-reference-notes.md` 同步转记。纯文档变更，未改代码；链接自检通过。
- **下一步**不变：B2 ② 先核实 `GetDeviceInfo` 操作码列表、录像键档位；B3 抓包等用户；离线可开 M2。

### 2026-12-29 · 参考项目补记：ProductivityToys/sevensee（SevenSee）
- 用户新增参考 <https://github.com/ProductivityToys/sevensee>：浅克隆到 `/tmp/ref-projects/sevensee/`，读完 `README.md` 与 `docs/INSTALL_GUIDE.md`（仓库仅此二文档 + 截图，无源码、无 LICENSE）。
- 定位：A7C（固件 2.00）「机内服务（第 7 页触控菜单）+ iOS/Android/桌面配套 App」，经 USB 服务模式安装、固件指纹校验、卸载与 SD 标记文件紧急旁路、蓝牙下发路由器密码、若 WiFi 5 GHz 自述 ~4.8 MB/s（2.4 GHz ~1 MB/s）；配对入口：蓝牙附近发现+6 位验证码 / 扫码 / IP。团队 Productivity Toys（`ProductivityToys`），README 致谢 @SummerMrX（夏天）。
- 结论：机内服务/固件改造路线**不采用**；仅作同赛道产品与交互参考（配对入口、脱敏诊断反馈、安装器回滚），并记录 5 GHz 自述的适用场景（相机作 STA 接入外部 5 GHz AP，非原厂 P2P 热点）供 `A7C_CAPABILITY.md` §5 第 8 条参考。
- 更新：`docs/REFERENCE_PROJECTS.md` 增 §4（原综合评估→§5、作者与致敬→§6、使用规则→§7）并补 sevensee 行；`README.md`「参考项目与致谢」加 sevensee 行；`docs/README.md` 描述；`docs/A7C_CAPABILITY.md` §4 5GHz 行、§1.4 待核实项、§5 第 8 条；`docs/spec/04`、`devdocs/HANDOFF.md` 章节引用 §4→§5；`devdocs/design/03-external-reference-notes.md` 加 SSE 来源、作者与事实 21–25；`PROGRESS.md` 加 D23、状态/提交行。
- 纯文档变更，未改代码；相对链接自检通过。**下一步**不变：B2 ② 先核实 `GetDeviceInfo` 操作码是否含 `0x923B`–`0x923E`、录像键 `0x500E` 档位；B3 抓包等用户；离线可开 M2。

### 2026-12-29 · M2 连接体验实现（M2-1～M2-5，离线全绿，真机待验收）
- 按 `IMPLEMENTATION_PLAN.md` M2 与外参思路（SonyCompanion / a7c-lut-studio，仅借思路不拷 GPL 代码）实现：
  - **M2-1 网络底座**：`camera_platform` Kotlin 新增 `bindCurrentWifiNetwork`（优先无 INTERNET 的 Wi-Fi，即相机直连 AP）、`requestCameraNetwork`（`WifiNetworkSpecifier` + 去 `NET_CAPABILITY_INTERNET` + 超时）、`unbindProcessNetwork`、`acquireMulticastLock`/`releaseMulticastLock`、`EventChannel` `dev.fiftyni.image/camera_network_events`（仅推 `available`/`lost` 类型，无 SSID/BSSID）；Dart facade 与 8 个单测。Manifest 补 `ACCESS_NETWORK_STATE`/`CHANGE_NETWORK_STATE`/`ACCESS_WIFI_STATE`/`CHANGE_WIFI_MULTICAST_STATE`。
  - **M2-2 权限流**：`ActivityAware` + `PluginRegistry.RequestPermissionsResultListener` 请求 Android 13+ `NEARBY_WIFI_DEVICES`（`neverForLocation`），`hasNetworkPermissions`/`requestNetworkPermissions`；拒绝后连接页给出降级提示（手动连接相机 Wi-Fi）与 2 个单测。
  - **M2-4 连接页**：`app/lib/services/camera_discovery.dart`（直连 `192.168.122.1` 优先、SSDP M-SEARCH 解析 LOCATION、可注入 `prober`/`ssdp`）；`app/lib/data/network_bridge.dart` + `connection_controller.dart`（状态机 `idle/preparing/discovering/connecting/connected/failed`、权限→绑定→发现→握手、配对引导）；`connect_page.dart` 改为发现列表/手动 IP/指定 SSID/探测日志折叠，保留 M1 探测屏能力；4  discovery + 5 controller + 2 widget 单测与中英词条。
  - **M2-5 断线重连**：监听 Wi-Fi `available`/`lost` 事件 + `WidgetsBindingObserver` 回前台，指数退避（1s→30s 上限）重连上次端点（2 个单测覆盖断线态与重连）。
- **验证**：`dart analyze`/`flutter analyze` 全包无问题；离线回归全绿（protocol 104 / replay 9 / device 5 / app 15 / plugin 7 + Python 23，共 Dart 145 + Python 23）；用 `/tmp/50ni-build` 副本 + `LD_PRELOAD=/tmp/nofutimes.so` 构建 debug APK 通过（Kotlin 编译验证，含一次 `PluginRegistry.RequestPermissionsResultListener` 接口修正）。
- **真机验收待用户**（AI 不声称真机通过）：① 相机热点开启后自动发现并连上；② 断 Wi-Fi 后重连成功；③ 拒绝 `NEARBY_WIFI_DEVICES` 权限有可读提示并可用手动 IP 兜底。做法见 [HANDOFF.md](HANDOFF.md) §4 新增条。
- **下一步**：用户对 M2 三项真机验收并回填；随后离线可开 M3（LiveView `GetObject 0xFFFFC002` + 取景帧队列），B2 ②③④/B3 仍等用户。

### 2026-12-29 · M2 真机启动闪退修复（安装验收时发现）
- 用户安装 M2 debug APK 后点击启动闪退；`adb shell dumpsys dropbox` 抓到 `data_app_crash`：`java.lang.RuntimeException: Methods marked with @UiThread must be executed on the main thread. Current thread: ConnectivityThread`，栈顶 `CameraPlatformPlugin$startNetworkWatcher$callback$1.onAvailable(CameraPlatformPlugin.kt:252)`。
- 根因：`ConnectivityManager.NetworkCallback` 回调运行在 `ConnectivityThread`，而 `EventChannel.EventSink.success` / `MethodChannel.Result` 需在主线程调用；启动时 `EventChannel.onListen` 注册 watcher 触发 `onAvailable` 即崩溃。
- 修复：`CameraPlatformPlugin` 加 `mainHandler = Handler(Looper.getMainLooper())` 与 `runOnMainThread`，把 `requestCameraNetwork` 与 `startNetworkWatcher` 的 `onAvailable`/`onUnavailable`/`onLost` 全部切到主线程；`startNetworkWatcher` 增加 `eventSink !== sink` 守卫避免 `onCancel` 后推送。
- 验证：重新构建 debug APK 并 `adb install -r`、启动复现，进程稳定存活、Flutter 引擎正常、dropbox 无新 `data_app_crash`（仅留修复前 14:29–14:30 的 5 条历史）。M2 三项真机验收仍待用户继续（本机 Android 12/SDK 31，`NEARBY_WIFI_DEVICES` 权限项不适用）。

### 2026-12-29 · 浅克隆参考项目代码地图 + 真机 5GHz / 属性项数回填（D25）
- 只读检查四个浅克隆项目（共 633 文件），新增 `devdocs/design/04-reference-code-map.md`：逐模块与关键文件的行号级定位（SC `core/ptp` 25 文件 / `core/ble` 8 文件 / `app` 控制器，ACL `phonelink` 15 文件 + 7790/BLE/状态机，ALS `js/core` 15 文件 + DLNA 64321/扫码/NFC/BLE/5GHz 桥，SSE 13 文件清单），并登记 5 处上游资料互相矛盾（SC WB `0x8010/0x8011` 文档与代码相反、ALS `NOTICE.md` 的 `X_GetContentList` 与 `dlna.js` 冲突、ALS 旧 README 与当前 BLE 源码冲突、SSE README/安装指南版本差、SC 无 7C 实机记录不可外推属性语义）。明确排除 GPL 源码、固件地址/偏移/符号与机身模组。
- 真机日志回填（本机 2.03，手机连 `DIRECT-auE1:ILCE-7C`）：
  - **5GHz 实测闭环**：`adb` 读 `Frequency: 5825MHz`（5GHz 信道 165，Wi‑Fi standard 5、Link speed 86 Mbps、RSSI −70）、网关 `192.168.122.1`、手机 `192.168.0.7/16`；`docs/A7C_CAPABILITY.md` §4/§5 第 8 条、`REFERENCE_PROJECTS.md` §3.2/§4.2/§4.3/§5、`03-external-reference-notes.md` #17/#24 已同步，关闭「原厂 P2P 是否 5GHz」待核实项；5GHz 实际吞吐上限、SevenSee 所述「相机作 STA 接外部 5GHz AP」场景仍待实测。
  - **属性表项数口径**：M1 收尾 97 项（可写 31，3626B，golden fixture）、M2 连接 96 项（可写 30，3105B）、diag6 增量刷新累计 96 项 → 属性集随相机状态动态变化，`A7C_CAPABILITY.md` §1.2/§6 与本文 §1 改为「96–97 项」，明确客户端以 8B 头 `recordCount` 为准、不得写死。另 `SDIO_GetExtDeviceInfo(300)` 见 260B/258B 两次读数。
  - M2 真机验收 ① 通过：App 显示「握手成功 · 当前阶段：connected」，探测日志完整走通 `InitCommandRequest/Ack`（GUID `9394…e776` 复用）→ `InitEventRequest/Ack` → `OpenSession(1)` → `SDIO_Connect(1/2/3)` → `SDIO_GetExtDeviceInfo(300)` → `GetDeviceInfo`（303B，31 ops/15 events/0 props）→ `0x9209 [0]`；修复后无新增崩溃。验收 ②（断 Wi‑Fi 重连）、③（权限拒绝降级）仍待用户。
- 未闭环不变：`GetDeviceInfo` 31 个操作码明细未 dump（RemoteTransfer `0x923B`–`0x923E` 仍待核实）、B2 ②③④、B3 抓包。
- 文档同步：`devdocs/README.md` 索引、`docs/REFERENCE_PROJECTS.md` 代码地图链接与 5GHz 口径、`devdocs/design/03-external-reference-notes.md` 事实 26–29 与矛盾登记、`docs/A7C_CAPABILITY.md`、`PROGRESS.md` D25 与 §1/§6。纯文档变更，代码与测试状态不变（Dart 145 + Python 23 全绿）。
- **下一步**：推进 M3（取景与状态，离线可开：`GetObject 0xFFFFC002` 轮询 + 三档 JPEG 解析兜底 + 状态栏）；或先让用户完成 M2 验收 ②③ 与 dump 31 个操作码。

### 2026-12-29 · M3 取景与状态实现（M3-1～M3-3，离线全绿，真机待验收，D26）
- 协议层（`packages/protocol`）：
  - `lib/src/liveview/live_view.dart`：`liveViewObjectHandle = 0xFFFFC002`、`LiveViewFrame`、`extractLiveViewFrame`（三档：offset 0 SOI / Sony 头 `u32 jpegOffset + u32 jpegSize` 校验边界与 SOI，支持 8B/16B 头 / SOI-EOI 扫描兜底）、`extractLiveViewJpeg`；JPEG 为 `Uint8List.sublistView` 零拷贝视图。
  - `lib/src/liveview/live_view_poller.dart`：`LiveViewPoller`（`fetchPayload` 注入、默认 33ms、`maxConsecutiveErrors=15`、同步广播流、待发帧队列长度 1 只保留最新、连续错误停止并暴露 `lastError`；用可取消 `Timer` 实现延时，`stop()` 立即取消定时器；`_loopActive` 守卫保证 stop→start 不产生并发双循环）。
  - `lib/src/liveview/camera_status.dart`：`CameraStatus.fromProperties` 读取 `0xD218/0xD20E/0xD249/0x500E/0xD21E/0x5007/0xD20D/0x5010/0x5005/0xD221/0xD278/0xD21D/0x5013`，格式化 `71%`/`1809`/`M`/`AUTO`/`F2.8`/`1/250 s`（`(1<<16)|250`）/`0.0 EV`/`AWB` 等；`formatExposureProgram` 1→M、2→P、3→A、4→S 其余十六进制；`formatShutterSpeed` 支持 `BULB`/`AUTO`/整数秒与分数秒。
  - `OperationCode.getObject = 0x1009`；`CameraSession.getObject(handle)`（幂等标签 `GetObject(0x1009,0x...)`）；`protocol.dart` 导出；`FakeCamera` 支持 `objectPayloads` 按句柄返回 DataIn 或 `0x2009`。
  - 测试：`test/live_view_test.dart` 新增 13 个（三档解析与零拷贝、属性/状态 golden 与空集合格式化、轮询器合并到最新帧/错误预算停止/最小间隔/stop-start 不并发、`CameraSession.getObject`）；`protocol` 117/117 全绿，`dart analyze` 无问题。
- App 层（`app/`）：
  - `lib/data/live_view_controller.dart`：`LiveSession` 抽象与 `PairingLiveSession`、`SessionOpener`（默认 `socketSessionOpener` 用 `Pairing` + `SocketTransport` 开持久会话）；`LiveViewController`（`open`、`reconnect`、`pause`、`resume`、`close`、`dispose`；`0xC203`/`0x4006` 事件合并刷新属性，刷新进行中再来的事件合并为最多一次补刷；轮询错误经 `GetObject` 非 OK 抛 `SessionException`）。
  - `lib/features/liveview/live_view_page.dart`：黑底取景（`StreamBuilder<LiveViewFrame>` + `RepaintBoundary` + `Image.memory(gaplessPlayback)`）、连接中/等待帧/失败提示、底部状态栏 8 个 chip（电量/剩余张数/模式/ISO/光圈/快门/补偿/白平衡）、`WidgetsBindingObserver` 生命周期暂停/恢复、工具栏重新连接。
  - `lib/features/connect/connect_page.dart`：`connected` 后显示「进入取景」按钮并 push `LiveViewPage(host, port)`；`lib/l10n/tables.dart` 补 6 条英文词条。
  - 测试：`test/live_view_test.dart` 7 个（controller 5：开持久会话并出帧/状态、事件合并刷新（在途刷新期间多事件只补刷一次）、pause/resume 不丢轮询且不并发、opener 失败留错误、GetObject 非 OK 错误预算停轮询；widget 2：渲染帧与 8 项状态栏、生命周期前后台切换暂停与恢复）；`widget_test.dart` 连接页断言「进入取景」；`app` 22/22 全绿，`flutter analyze` 无问题。
- 全仓库回归：protocol 117、protocol_replay 9、device 5、app 22、camera_platform 6、Python tools 23，全绿；各包 analyze 无问题。本机 `flutter test` 需 `NO_PROXY=localhost,127.0.0.1` 并清空代理环境变量（否则 flutter_tester WebSocket 失败）。
- 真机观察（2026-12-29 16:00）：用户重连相机后「进入取景」**已能看到实时取景画面**；此前一次停在「等待取景帧…」是轮询失败被 UI 吞掉（`5be2ec7` 已补错误上浮/诊断显示，首错日志未留存），重连后正常出帧。
- 未做/待用户验收：M3 三项真机验收（取景 ≥10fps 帧率；相机切模式/改参数后状态栏跟随；切后台回前台不黑屏）——相机没电，待充电后逐项确认；AI 不声称真机通过。M2 验收 ②③、B2 ②③④、B3 抓包仍待用户。已知取舍：M3 取景页另开持久会话（连接页探测会话已关闭），PTP 单会话下不能与其它会话并存；实时解码首版未用 isolate，若真机卡顿再优化。
- **下一步**：用户装新 debug APK 验 M3（连相机热点 → 握手成功 →「进入取景」→ 看帧率/状态栏/切模式/切后台）；随后 M4 拍摄与录像（`SDIO_ControlDevice` 按键 + `0x5013`/事件），或先补 M2 验收 ②③ 与 `GetDeviceInfo` 31 操作码 dump。

### 2026-12-29 · M4 拍摄与录像协议层实现（M4-1～M4-4 协议侧，离线全绿，App 待做，D27）
- `packages/protocol/lib/src/capture/`：
  - `shooting_controller.dart`：`ShootingController.captureStill` 顺序 `S1↓ → 160ms → S2↓ → 80ms → S2↑ → 40ms → S1↑ → 60ms`（取值参照 SonyCompanion `triggerShutter`），任一步失败仍尽力执行释放步骤并保留首个失败；`halfPress`/`releaseHalfPress`/`requestOneShooting`；可选 PostView 拉取（失败通过 `postViewError` 上报而不否定快门结果）。
  - `recording_controller.dart`：`RecordingController.start/stop/toggle` 用 `MovieRecButton(0xD2C8)` Down 80ms→Up 80ms 点按，`PropertyWatcher` 等 `0xD21D != 0`（或 ==0）确认，区分事件确认与轮询确认；已处于目标状态时不发按键。
  - `property_controls.dart`：`PropertyControl.describe`（枚举可选值 / Range 256 项上限）、`PropertyEditor.validate/write`（能力 + 类型 + Range 步进 + 枚举校验；`0x9205` 写入后由 `0x9209 [1]` 确认，相机已接受但未确认返回 `ok:true, confirmed:false` 带提示）、`formatPropertyValue`（光圈/快门/ISO/EV/WB/曝光模式/对焦模式/AF 区域标签）。
  - `post_view.dart`：`ShootingFileInfo`（`0xD215` bit15 就绪、bits0..14 文件 ID）、`PostViewClient.waitAndFetch/fetchPreview`（`GetObjectInfo(0xFFFFC001)` + `GetPartialObject(0x101B)` 512KiB 分片、4MiB 上限、空分片报错）；`afterFileId` 跳过上一次的旧 ready 标志。
  - `property_watcher.dart`：`PropertyWatcher.isPropertyEvent`（`0xC203`/`0x4006`/`0x400D`）与 `waitFor`（先刷新、命中即返回，否则等待事件唤醒或 200ms 轮询，超时抛 `CaptureException`）。
  - `capture_exception.dart`：`CaptureException`（stage/message/code/hint）与 `captureFailureHint`（常见 PTP/Sony 响应码的中文提示）。
- 基础层：`CameraSession.getPartialObject`、`CameraSession.setProperty`（异步校验 + `DevicePropertyCodec.encodeSingleValue`，控制/写入不重试）；`DevicePropertyRecord` 增 `writeBlockReason`、`selectableValues`、`validateWrite`；`FakeCamera` 扩展控制/写属性拒绝注入、`GetPartialObject` 分片响应与调用记录。
- 测试：`packages/protocol/test/capture_test.dart` 16 个（Shooting 5：顺序/数据 u16/时序/失败仍释放/半按与单拍/PostView 分片与超时；Recording 5：事件确认/已录制不发键/纯轮询确认/未确认超时报提示/按键被拒提示；PropertyEditor 5：真机 golden 参数描述与不可写判定/校验与拒绝写入/写入 u16 并确认/相机拒绝/未确认超时；Session 1：缺失与只读属性写拒绝）。protocol 133、replay 9、device 5、app 22 全绿；各包 analyze 无问题。
- 文档：`docs/spec/06-events-and-controls.md` §2.2 补 SonyCompanion 参照时序；`devdocs/IMPLEMENTATION_PLAN.md` M4 段补状态说明。
- 未做：M4 App 层（参数面板页、快门/录像按钮、PostView 预览弹层、把 M3 `LiveViewController` 接到 `LiveSession` 上）；M4 真机验收（真实拍一张、录像 10s 起停、改 3 个参数相机确认）待相机充电且用户验收；AI 不声称真机通过。`RequestOneShooting` 发送值 `Down(2)` 与 AF 模式/区域枚举 A7C 实值待真机确认。
- **下一步**：App 层接入 M4（`LiveViewController` 暴露 `CameraSession` 或新建 `CaptureController`；取景页加快门/录像/参数入口；状态栏与 M3 `CameraStatus` 复用）；相机充电后补 M3 三项验收与 M4 真机验收。

---

### 2026-12-30 · M4 App 层接入（取景页快门/录像/参数面板/PostView，离线全绿，真机待验，D28）

- 协议层可测性：新增 `packages/protocol/lib/src/capture/capture_session.dart`（窄接口：`properties/events/refreshProperties/controlDevice/setProperty/getObjectInfo/getPartialObject`）；`CameraSession implements CaptureSession`；五个 capture 控制器/工具改依赖 `CaptureSession`，protocol 133 全绿。
- App 数据层：`app/lib/data/live_view_controller.dart` 的 `LiveSession implements CaptureSession`（`PairingLiveSession` 委托 `connection.session`）、暴露 `session` 与 `refreshStatus()`；新增 `app/lib/data/capture_controller.dart`：`CaptureController` 持有 `ShootingController`/`RecordingController`/`PropertyEditor`，状态 `isCapturing/isRecordingBusy/isRecording/recordingSeconds/postView/captureMessage/recordingMessage` 与 `captureStill()/toggleRecording()/writeProperty()/dismissPostView()`；参数面板列表 `kParameterPanelCodes`（拍摄模式/ISO/光圈/快门/曝光补偿/白平衡/对焦模式/对焦区域）+ 中文标题表。
- App UI：`app/lib/features/liveview/live_view_page.dart` 新增底部控制条（参数 `open-params`、录像 `record-button` + `recording-indicator`、快门 `shutter-button`）、消息条（错误红/信息主色）、PostView 预览 `AlertDialog`（文件 ID + 大小 + 关闭）；`_syncCapture()` 随会话建立/重连重建并释放 `CaptureController`；新增 `app/lib/features/liveview/property_panel.dart`：`PropertyPanel` 列出可调/只读（`writeBlockReason`）参数，点击弹 `SimpleDialog` 选值，写入后显示 `propertyWriteResultText`（已写入并确认 / 已写入但未确认 / 写入失败+原因）并刷新状态栏；`app/lib/l10n/tables.dart` 补 16 词条。
- 测试：`app/test/support/fake_capture_session.dart`（内存假会话：控制拒绝、属性写拒绝、PostView 对象信息/分片、`updateProperty`）；`app/test/capture_controller_test.dart` 11 个（7 个控制器测试：快门成功含 PostView、快门失败仍释放、录像起停、录像失败、参数写入确认、非法值拦截、相机拒绝映射；4 个 widget 测试：快门→PostView 弹窗、失败提示、录像按钮切换与指示、参数面板选值写入并刷新状态栏）；`live_view_test.dart` 假会话补 `CaptureSession` 接口。
- 修复：`PropertyWatcher`/`RecordingController` 中 `await sub.cancel()` 在 `flutter_test` 假异步环境中永不完成（导致 widget 测试卡在捕获/录像中），改为 `unawaited(sub.cancel())`（取消同步生效，真实环境行为不变）。
- 回归：protocol 133 / replay 9 / device 5 / app 33（+11）/ camera_platform 6 / Python 23 全绿；各包 analyze 无问题。
- 未做真机验收（AI 不声称真机通过）：真实拍一张（PostView 预览）、录像 10s 起停、改 3 个参数相机确认；`RequestOneShooting` 发 `Down(2)`、AF 模式/区域枚举 A7C 实值仍待真机确认；M3 三项验收（帧率/模式跟随/回前台）待相机充电。
- 下一步：构建 debug APK 交用户真机验收 M3 余项 + M4；通过后进入 M5 卡内浏览与下载。

### 2026-12-30 · 交接收尾：M4 APK 装机 + 交接文档更新（供下一位 AI 接手）

- 构建产物：`/tmp/50ni-build/app/build/app/outputs/flutter-apk/app-debug.apk`（由 `a8726c6` 源码构建，210,509,976 B，含 M4 App 层）。
- 装机：`adb install -r` 成功，`dev.fiftyni.image` 的 `lastUpdateTime=2026-12-30 15:51:03`（GIA-AN00 / Android 12）；覆盖了此前 12:32 的 `runExperiments` 实验包。
- 同步状态：工作区干净，`main = origin/main = a8726c6`（含本次文档提交后前移）。
- 交接文档更新：`HANDOFF.md` 标题与头部时间改为 2026-12-30 16:00、§0 修正过时的测试计数（最新 `a8726c6`，Dart 186 + Python 23）并补「最新 debug APK 已装机」条目、§2「当前手机上的 APK」改为已覆盖说明、§3.7 下一步改为待真机验收、§4 新增「给下一位 AI 的接手清单」（先 `git pull` → 读文档 → 等真机验收结果 → 回填 PROGRESS/文档 → 无法上真机时的离线备选）；`PROGRESS.md` 最近提交行、§2 焦点与本条同步。
- 交接口径：AI 不声称真机通过；M3 余项（≥10fps / 模式切换跟随 / 回前台不黑屏）与 M4 真机（拍一张含 PostView、录像 10s 起停、改 3 参数并相机确认）均待用户验收；`RequestOneShooting` 发 `Down(2)`、AF 模式/区域枚举 A7C 实值待真机确认。

### 2026-12-30 · 连接体验修复：按索尼 SSID 规律扫描并检测相机热点 Wi-Fi（D29）

- 背景：用户反馈连接页「检测 Wi-Fi」不工作（此前只探测 `192.168.122.1` + SSDP，未连接相机热点时必然无结果，且不能列出附近 Wi-Fi）。索尼相机 P2P 热点命名为 `DIRECT-<4位随机>:<机型>`（本机实测 `DIRECT-auE1:ILCE-7C`），可按规律匹配。
- 协议/平台：`camera_platform` Kotlin 新增 `scanWifiNetworks`（1.5s 等待首次扫描结果，按 SSID 去重取最强 RSSI）、`hasWifiScanPermissions`、`requestWifiScanPermissions`；`onRequestPermissionsResult` 改为仅按本次请求权限判定（不再用 `hasNetworkPermissions` 兜底）；`scanRuntimePermissions` = `ACCESS_FINE_LOCATION` + Android 13+ `NEARBY_WIFI_DEVICES`；Manifest 加 `ACCESS_FINE_LOCATION`/`CHANGE_WIFI_STATE`。
- Dart：`CameraPlatform` 新增扫描门面与 `WifiNetworkInfo`/`WifiScanOutcome`/`WifiScanError`；`CameraDiscovery.isSonyCameraSsid`/`rankCameraWifiNetworks`（过滤非索尼 `DIRECT-` 设备，ILCE-7C 优先）；`NetworkBridge`/`CameraPlatformBridge` 加 3 个扫描方法；`ConnectionController.scanWifi()` 处理权限请求与定位服务/权限/Wi-Fi 关闭等失败提示；`discover()` 空结果提示引导点「检测相机 Wi-Fi」。
- UI：连接页加「检测相机 Wi-Fi」按钮、检测到的相机热点卡片（SSID + 信号强弱）、密码弹窗（可选，提示相机屏幕密码）、连接后自动发现并连接首个端点；空发现文案与 10 条中英词条更新。
- 验证：离线回归 app 39（+6：SSID 匹配 1、排序过滤 1、scanWifi 3、widget 1）/ camera_platform 7（+1）/ protocol 133 / replay 9 / device 5 / Python 23 全绿，analyze 无问题；debug APK 构建并 `adb install -r` 到手机（`lastUpdateTime=2026-12-30 16:01:32`）。真机验证待用户（AI 不声称通过）：开启定位权限与定位服务 → 相机进「使用智能手机控制」等待连接界面 → 点「检测相机 Wi-Fi」应列出 `DIRECT-auE1:ILCE-7C` → 点选输密码（若有无密码则留空）→ 连接成功后自动发现并握手。

### 2026-12-30 · 修复 Wi-Fi 检测权限回调崩溃与密码弹窗红屏

- 现象：真机首次点「检测相机 Wi-Fi」授权定位后 App 闪退；重新打开后选热点输密码连接时出现红屏 `framework.dart: '_dependents.isEmpty': is not true`。
- 根因 1（闪退）：`CameraPlatformPlugin.onMethodCall` 中 `"requestNetworkPermissions" -> result.success(requestNetworkPermissions(result))` / `"requestWifiScanPermissions" -> result.success(...)` 在需要弹权限框时（方法返回 false 走异步回调）仍立即 `result.success(false)`，随后 `onRequestPermissionsResult` 再次 `result.success(allGranted)` → `IllegalStateException: Reply already submitted`（logcat crash buffer 已确认，`CameraPlatformPlugin.kt:451`）。隐藏问题：Android 13+ 首次请求 `NEARBY_WIFI_DEVICES` 同样会触发。修复：仅当方法同步返回 true 时才在这里回复；异步路径交给权限回调。
- 根因 2（红屏）：`_showJoinDialog` 在 `await showDialog` 返回后立即 `passwordController.dispose()`，此时对话框退场动画尚未结束、`TextField` 仍在树上，路由销毁阶段访问已释放控制器引发框架解挂异常（红屏）。修复：抽出 `_JoinWifiDialog` StatefulWidget，由 State.dispose 在路由移除后释放控制器。
- 验证：`flutter analyze` 无问题；app 39 / camera_platform 7 离线测试全绿；重建 debug APK 并 `adb install -r`（`lastUpdateTime=2026-12-30 16:11:12`，定位权限已授予）；真机复测待用户。

### 2026-12-30 · 修复真机「已拍摄但预览获取失败」：PostView 改为探测 GetObjectInfo(0xFFFFC001)（D30）

- 现场：真机 M4 首次实拍成功出片（快门序列 S1↓160ms→S2↓80ms→S2↑→40ms→S1↑ 均 OK，相机随后对取景 GetObject 返回 AccessDenied=写入中），但 App 报「已拍摄，但预览获取失败：等待新拍预览(0xD215): 等待超时（8000ms）」。
- 根因：PostView 等待逻辑把 `0xD215` bit15 当唯一就绪信号；核实参考资料（sony-camera-ptp、wiredraw A7C 会话分析等）后确认：`0xD215` 低 15 位是待取文件**数量**而非文件 ID，且在 A7C 上未必及时置 bit15；A7C 的可用性信号是 `GetObjectInfo(0xFFFFC001)`（空闲 OK+空数据，拍完返回真实 ObjectInfo），下载用 `GetPartialObject(0x101B)` 分片（IED 1 MB 步进）。
- 修复：`post_view.dart` 重写等待逻辑——每 200ms 探测 `GetObjectInfo(0xFFFFC001)`，拍前 `snapshot()` 旧预览身份，出现新对象即分片下载；超时报错携带探测次数、`0xD215` 最新值、最后一次探测结果（空数据/错误/仍是旧预览/下载失败原因），App 端 `[cap]` 日志输出到 logcat；`ShootingController` 在按快门前取基线、支持 `onLog`；`CameraSession.getObjectInfo` 空数据不再当解析失败；下载容错（提前结束容忍、JPEG 校验、RAW 超限提示）；`PostViewResult.fileId` → `filename`，弹窗显示 `文件名 · 大小`。
- 验证：protocol 134（新增「旧预览不误取」测试）/ app 39 全绿，analyze 无问题；debug APK 16:30 已装机。真机复测待用户（AI 不声称通过）：拍照后应弹出预览对话框（显示 `DSC0xxxx.JPG · xxx KB` 与缩略图）；若仍失败，把界面报错或 `adb logcat -s flutter:I | grep '\[cap\]'` 发回即可定位。

## 8. 本文件的更新约定

- 每次任务完成：改 §1 对应里程碑「状态/完成度/证据」，在 §7 末尾追加一条（`### YYYY-MM-DD · 标题` + 结论/证据/下一步）。
- 每发现或解除阻塞：改 §3；决策：追加 §4（编号续 D11…）；风险新进展：改 §5。
- 里程碑完成：状态改「完成」前必须有**证据链接**（提交/PR/tag/实测回填），否则只能写「待验收」。
- 每次协作会话收尾（AI 或人）：确认 §1–§3 与事实一致，再补 §7 一条总结。
