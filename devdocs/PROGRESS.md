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
| M2 | Flutter 外壳与连接体验 | 4 天 | **待验收**（连接体验重设计已实施、离线全绿；真机 1/3 通过 + 重设计 7 条待验） | 5/5 任务实现（M2-1～M2-5）+ M2-6 重设计已实现（D32），1/3 真机验收项 + 重设计 7 条待验 | 自动发现并连上；断 Wi-Fi 重连成功；权限拒绝有可读提示 | 依赖 M1；离线全绿（Dart 145 + Python 23）+ debug APK 构建通过；① 自动发现并握手成功已实测（App 显示「握手成功 · 当前阶段：connected」，原厂 P2P 热点 5GHz/5825MHz）；② 断 Wi‑Fi 重连、③ 权限拒绝降级待用户按 `HANDOFF.md` 验收（Android 12/SDK31 下 `NEARBY_WIFI_DEVICES` 不适用） |
| M3 | 取景与状态 | 3 天 | **部分验收**（真机已见取景画面，帧率/模式跟随/回前台待相机充电后验） | 3/3 任务实现（M3-1～M3-3） | 取景 ≥ 10fps；相机模式切换 UI 跟随；回前台不黑屏 | 依赖 M2；`packages/protocol`：`liveview/live_view.dart`（三档 JPEG 解析 + 零拷贝视图）、`liveview/live_view_poller.dart`（33ms 节流、队列长度 1 合并、连续错误预算、可取消延时 Timer 防暂停残留）、`liveview/camera_status.dart`（8 项状态标签 + 曝光/快门格式化）、`CameraSession.getObject(0x1009)`、`OperationCode.getObject`；`app`：`data/live_view_controller.dart`（持久会话 `LiveSession`、`0xC203`/`0x4006` 合并刷新、pause/resume/close/reconnect）、`features/liveview/live_view_page.dart`（黑底取景 + 状态栏 8 chip + 生命周期）、连接页「进入取景」入口、l10n 6 条；测试：protocol +13（`live_view_test.dart` 12 + 轮询器并发回归 1，共 117）、app +7（`live_view_test.dart` 5 controller + 2 widget，共 22）+ widget_test 断言「进入取景」；**真机 ≥10fps 与模式切换待用户验收** |
| M4 | 拍摄与录像 | 5 天 | **实现完成，待真机验收** | 协议层 4/4 + App 层完成（取景页控件/参数面板/PostView 预览，离线测试 11 个） | 真实拍照成功；录像 10s 起停事件一致；改 3 个参数相机确认 | 依赖 M3；`packages/protocol`：`capture/shooting_controller.dart`（S1↓ 160ms → S2↓ 80ms → S2↑ → 40ms → S1↑ → 60ms settle，失败也释放、`RequestOneShooting`）、`capture/recording_controller.dart`（`MovieRecButton` 80/80ms 点按 + `0xD21D` 事件/轮询确认、`0xD261` 时长）、`capture/property_controls.dart`（`PropertyControl`/`PropertyEditor` 能力探测、可选值与范围校验、`0x9205` 写后确认）、`capture/post_view.dart`（`ShootingFileInfo 0xD215` 等待 + `GetObjectInfo(0xFFFFC001)` + `GetPartialObject(0x101B)` 分片）、`capture/property_watcher.dart`（事件唤醒 + 200ms 轮询兜底）、`capture/capture_exception.dart`（阶段/响应码/排障提示）；`CameraSession.setProperty/getPartialObject`、`DevicePropertyRecord` 写校验与可选值；测试 `capture_test.dart` 16 个（协议 133）；**App 参数面板/快门/录像 UI 已接入（离线全绿），真机未验** |
| M5 | 卡内浏览与下载（智能控制） | 5 天 | 未开始 | 0% | 浏览 100+ 项不崩；下 JPEG+视频成功；杀进程可续传 | 依赖 M4；结论受 M0-1 影响 |
| M6 | 全量存取：PC Remote 与 USB | 4 天 | 未开始 | 0% | PC Remote 下到 ARW；USB MTP 读旧 ARW；删除结论落地 | 依赖 M5；结论受 M0-1 影响 |
| M7 | 打磨与发布 | 4 天 | 未开始 | 0% | v1.0.0 tag；新用户照 README 5 分钟连上；诊断包可脱敏导出 | 依赖 M6 |

> 状态取值：`未开始 / 进行中 / 阻塞 / 待验收 / 完成`。

---

## 2. 当前焦点：M0 余项（等用户）/ M3+M4 真机验收

M0 是**唯一需要真相机**的阶段；其余开发可离线（假相机 / pcap 回放）推进。M4 协议层与 App 层均已实现、离线全绿；**最新 debug APK（`a8726c6`）已于 2026-12-30 15:51 用 `adb install -r` 安装到手机（GIA-AN00，`dev.fiftyni.image`）**，真机焦点为相机充电后做 M3 三项验收与 M4 真机验收（真实拍一张、录像 10s 起停、改 3 个参数相机确认），以及 M0 余项 B2/B3（等用户）。交接文档 `devdocs/HANDOFF.md` 已按此刻现场更新，可直接交给下一位 AI/开发者接手。

**2026-12-31 新增焦点 · 连接体验重设计待真机验收**：`devdocs/design/05-connection-experience-redesign.md` 的 §5.1–§5.6 与 §6 界面规格已一次做完（决策 D32），新 debug APK 已构建并**装机**（2026-12-31 12:15 `adb install -r` 到 GIA-AN00，`lastUpdateTime 2026-12-31 12:15:40`；启动无崩溃，收起态/展开态/菜单三项界面已在真机目视确认）。真机焦点：`design/05` §9 的 7 条验收清单（点「连接」一次成功 / 故意输错密码自动重输 / 不点系统确认框等超时后密码仍在 / 重启 App 密码仍在 / 菜单「忘记相机密码」生效且无提示 / 5 分钟内确认框不反复弹 / 启动默认收起）。其中「认证失败广播能否在荣耀 Android 12 收到」仍为 **C 待实测**，收不到则自动走「同 SSID 连续第 2 次失败按密码错处理」的兜底，行为不变。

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
| B8 | FAQ 页、设置页与教程的真机验收（见 `design/06` §6.2、`design/08` §4.2） | 底栏三项及顺序 / FAQ 默认折叠与教程可读性 / 设置页忘记密码与主题切换 / 按教程第 1 步后能否保持 ≥5 min 不掉线 | **部分完成**：三横线菜单三项顺序「主页 / 设置 / 常见问题」曾于 2026-12-31 23:57 装机后真机目视 + `uiautomator dump` 确认（y=132/276/420），但**2027-01-01 D39 已改为底部导航栏，该条需按新形态复验**（见 `design/08` §4.2 共 5 条）；其余 4 条等用户执行。离线全绿（app 72），教程里第 1/3/4 步均标「待验证」 |
| B7 | 路 3 分级恢复的 5 项真机验收（见 `design/05` §14.7） | 静默登记 / 无弹框回连 / 耗尽跳设置页是否真的有效 | **已实测（2026-12-31 23:21–23:30，GIA-AN00）**：① 静默登记 `status=0`（部分成立，但 `dumpsys wifi` 中 App 名下 suggestion 显示为 `DI1776D531` 而非相机热点，存疑）；② 无弹框回连 **失败**（`getConfiguredNetworks not allowed for uid=10244`，三级阶梯直接落到 specifier 并弹 `NetworkRequestDialogActivity`）；③ `enableNetwork` 路径 **不可用**；④ 耗尽跳设置页 **未生效**（App 在后台，`Background activity start ... result: 102`）；⑤ 取景自动恢复 **未验证**（`startNetworkWatcher.onLost` 依赖 `getNetworkCapabilities` 判断，网络已丢时返回 null，未发出 `lost`，Dart 仍显示 `connected`）。详见 §7 末条流水 |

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
| D31 | 2026-12-30 | **M4 真机遥控快门未生效（回填自 `HANDOFF.md` §3.9）**：两次真机按快门都拿到 `S2 响应 0x2001`（命令层 OK），但相机**无快门声、无新照片、机身无报错**；`0xD215` 恒 `0x0000`、`GetObjectInfo(0xFFFFC001)` 恒 OK+空数据；取景 `GetObject(0xFFFFC002)` 自按下前已持续 `AccessDenied (0x200f)`（画面为冻结旧帧）。→ 首要问题不是 PostView，而是**遥控快门未生效**（与录像键「命令 OK 但无动作」同症状）；离线全绿但真机未通过 | `devdocs/HANDOFF.md` §3.9（2026-12-30 16:37–16:45 真机日志） |
| D32 | 2026-12-31 | **连接体验修复与连接界面重设计（`design/05` 一次做完）**：原生层新增 supplicant 认证失败广播（`authError` / `attempts` / `reason=auth_failed`）、旧键 `suggestion_ssid`/`suggestion_password` → `wifi_password:<ssid>` 首次读取迁移、双键清除、重抢由固定 1.5 s 改 1.5→3→6→12→24 s 退避（上限 30 s）并在达上限后发 `reacquire_exhausted`、同一时刻只允许一个 join 在飞；Dart 侧「输入即保存」、确证密码错自动要求重输（同 SSID 连续第 2 次失败兜底）、`probeCamera` 改真一键（唯一相机热点自动 join → 链路就绪轮询 → 握手）、切网/回前台清 `endpoints`/`selected`、重连前校验当前 SSID；UI 按 §6 重排（默认收起状态条 + 右上角三横线菜单 + 圆角矩形上列 + 常显热点列表 + 统一长条「连接」键），删除「在系统设置登记一次」整条调用链 | `devdocs/design/05-connection-experience-redesign.md`；离线全绿（app 63 / plugin 15），真机 7 条清单待用户 |
| D33 | 2026-12-31 | **路 3「不弹框恢复」**：不追求阻止 ROM 切网（决策链为 `HwAutoConnectManager` + `WifiNetworkSelector` + `connectFromUser=false`，App 无法干预），改为连上后静默 `addNetworkSuggestions` 登记候选 + 掉线分级恢复（① 观察窗口内系统自己回连→`bindProcessToNetwork`+`camera_ready`；② `tryEnableSavedNetwork` 静默回连再观察 2 s；③ 最后才 `WifiNetworkSpecifier`）+ 5 次耗尽后一次性跳普通 WLAN 设置页并发 `reacquire_exhausted`；Dart 侧新增该事件的可执行状态文案；不加回「系统登记一次」UI、`bindSocket` 由 `bindProcessToNetwork` 覆盖、不动系统设置键 | `design/05` §14、`design/03` 检索留痕；离线全绿（app 66 / plugin 15 / protocol 139 / replay 9 / device 5），`flutter build apk --debug` 通过；真机 5 条待用户（B7） |

| D34 | 2026-12-31 | **连接稳定性改为文档兜底：三横线菜单加 FAQ + 教程**（用户新指派，不做路 1 系统设置改动、不改路 3 恢复逻辑）：`PopupMenuButton` 不支持嵌二级菜单，故「子菜单」实现为菜单第二项「常见问题」→ `Navigator.push` 进只读 `FaqPage` → 页内问题列表 + 展开式教程；教程母本为 `design/06` §4，含现象、ROM 选网成因与真机证据、5 步操作（**明确区分已实测有效 / 已实测单独不够 / 待验证**）、已知做不到的事、验证步骤与进阶 adb 只读核对；长正文暂仅中文、短标签走 l10n。`design/05` §6.1 菜单规格与 `devdocs/README.md` 索引同步修订 | `design/06`（新）、`app/lib/features/faq/faq_page.dart`（新）、`connect_page.dart`、`l10n/tables.dart`、`widget_test.dart`、`design/03` 留痕、`devdocs/README.md`、`design/05` §6.1；离线全绿（app 67 / plugin 15 / protocol 139 / replay 9 / device 5），真机验收待用户 |

| D35 | 2026-12-31 | **菜单定稿为三项 + 设置页**：用户明确 FAQ 保持「一个页面 + 答案折叠、点击打开」，菜单再加「设置」与「主页」（后者为正式名称），并把「忘记相机密码」**移入设置页**；设置页另加「主题设置」。最终菜单 = 常见问题 / 设置 / 主页；`home` 用 `Navigator.popUntil(route.isFirst)`，在连接页为无操作。主题设置复用 phonekit `AppTheme.presets`（6 配色）与 `ThemeController.apply()`，**不调用** `pickTheme`（其 `_ThemeDots` 63px→58px 溢出，离线测试复现 6 个 RenderFlex 异常），改自绘无圆点 bottom sheet、不动 UI 基座；设置页忘记密码用 `Future<void> Function()` 回调注入，不依赖 `data/` | `app/lib/features/settings/settings_page.dart`（新）、`connect_page.dart`、`l10n/tables.dart`、`widget_test.dart`、`design/06` §3/§5/§6、`design/05` §6.1、`devdocs/README.md`、`design/03` 留痕；离线全绿（app 69 / plugin 15 / protocol 139 / replay 9 / device 5），真机验收待用户（B8） |

| D36 | 2026-12-31 | **菜单顺序调整**：用户要求「主页在上、设置居中、常见问题最后」，故 `itemBuilder` 顺序由 `faq / settings / home` 改为 `home / settings / faq`；`_onMenuSelected` 三分支逻辑不变，只改显示顺序。测试新增 `widgetList<PopupMenuItem<String>>` 的 value 顺序断言 `['home','settings','faq']`。构建 debug APK 并装机（`lastUpdateTime 2026-12-31 23:56:46`），真机 `uiautomator dump` 与截图确认顺序正确 | `connect_page.dart`、`widget_test.dart`、`design/06` §3.2.1/§3.3/§5.3/§6.2、`design/05` §6.1、`devdocs/README.md`、`design/03` 留痕；`flutter analyze` 无问题、app 69/69、`flutter build apk --debug` 通过并装机，真机菜单顺序已确认 |
| D37 | 2027-01-01 | **真机两个问题（①需要点两次才能发现相机 ②连不上）的取证与修复**：①**`DI1776D531` 的定性更正**——`dumpsys wifi` 显示它是框架给本 App 网络请求起的**内部 configKey**（`configKey=DI1776D531 uid=10244 name=dev.fiftyni.image`），相机热点真实 SSID 仍是 `DIRECT-auE1:ILCE-7C`（`mUserApprovedAccessPointMap` 与 `NETWORK_CONNECTION_EVENT "DIRECT-auE1:ILCE-7C"WPA_PSK` 两处互证），故 D33 真机验收里「suggestion 显示为 DI1776D531 而非相机热点，存疑」**不是 SSID 不匹配**；②**扫描缓存会过期十分钟**——`cmd wifi list-scan-results` 的条目 `Age(sec)=613`，被限流的 `startScan()` 原样返回这份陈旧缓存，原生扫描因此改为**轮询式**（400 ms × 15 次，结果集一变化就提前返回），并让扫描结果附带 BSSID、连上后记住相机 BSSID；③**一次点按即可发起连接**——`probeCamera` 在**扫描为空**时改用**已记住的相机 SSID** 直接发起 specifier 请求（系统自己会去找 AP），不再要求先扫到热点；④**密码框关闭输入法自动更正/联想并加「显示密码」开关**（真机出现过相机密码 `fUp6t9me` 被存成 `fUp6T9me`）；⑤此刻相机 BSSID `76:7a:90:0c:cf:81` **不在任何扫描结果里**，当前无法连上属物理环境（相机热点未广播） | `devdocs/design/05` §15；离线全绿（app 71 / plugin 16 / protocol 139 / replay 9 / device 5），`flutter build apk --debug` 通过并装机，真机复测待用户 |
| D38 | 2027-01-01 | **拍摄时延预算与提速**：用户反馈「拍摄照片的速度太慢了」，本轮把一次拍摄拆成分段预算再逐段消掉与「拍到」无关的固定开销：①**固定 900 ms 半按盲等改为合焦门控**（`design/03` D31 条目早有结论但代码未实施）——缓存 `0xD213 ∈ {2,5,6}`（官方枚举 2/5/6 与参考实现一致）即立刻按 S2，否则等 220 ms 后每 110 ms 读一次 `0xD213`，上限 600 ms / 4 次探测，**只会更快不会更慢**；②拍后诊断属性刷新后置到预览取回之后，不与预览下载抢命令通道；③PostView 探测间隔 200→100 ms、下载分片 512 KB→1 MiB；④**两阶段反馈**：快门释放即回调，App 立刻显示「已拍摄 · 正在取预览…」，预览到手再补「已拍摄 · 预览 N KB」；⑤新增分段耗时埋点 `[cap] 拍摄时序：合计 N ms（…）`，以后「慢」有据可查 | `devdocs/design/07-capture-latency-budget.md`；离线全绿（app 72 / protocol 142 / camera_platform 16 / replay 9 / device 5），`flutter build apk --debug` 通过并装机（00:33:03），真机分段耗时待用户实测 |

| D39 | 2027-01-01 | **三横线菜单改为底部导航栏（D39）**：用户要求「将三横线菜单改为底部按钮」，在「A 连接页底部三按钮条」与「B 全 App 底部标签栏」两案中**选定 B**。新增 `app/lib/home_shell.dart`（`HomeShell`：全 App **唯一** `Scaffold` + 标题随栏目变 + `IndexedStack` + Material 3 `NavigationBar` 三目的地「主页 / 设置 / 常见问题」；壳持有 `ConnectionController` 并实现「忘记相机密码」回调）；`app.dart` 的 `home` 改为 `HomeShell`；`ConnectPage`/`SettingsPage`/`FaqPage` 去掉各自 `Scaffold` 与标题栏、降级为栏目内容（连接页同时移除三横线菜单与 `_onMenuSelected`）。**关键取舍**：三个栏目各带 `Scaffold` 会让 `ScaffoldMessenger` 把 snack bar 投给最后注册的 `Scaffold`（`IndexedStack` 会同时建出三个）→ 提示会落进不可见的 FAQ 栏目，故改为壳内唯一 `Scaffold`；连接栏目必须常驻（切走再回来不重跑探测），设置/FAQ 惰性构建；取景页仍是 push 的独立 route，底栏不出现 | `devdocs/design/08-bottom-navigation-shell.md`（结构规格与真机验收清单） |

| D40 | 2027-01-01 | **系统确认框被关掉时快速失败**：用户反馈「点探测相机，失败后卡住」。取证：01:05:20 系统确认框（`com.android.settings/.wifi.NetworkRequestDialogActivity`）弹出、01:05:21 被关掉（无任何关联动作）、01:06:20 才报 `join timeout`——**框架在用户取消时不回调 `onUnavailable()`，App 空等满 60 s 且界面全灰**；超时文案还让用户去点一个**根本不存在的「连接」按钮**（弹框在相机没开机时写「找不到设备」+「取消/重试」）。改动：Dart `joinWifi` 用 `Future.any` 与「取消信号」赛跑，信号由 `onAppResumed()` 触发（回前台 = 确认框被关），`joinCancelGrace` 默认 6 s 后复查手机是否已在相机热点（不误杀正在关联的正常连接）；取消**不算失败**（不清密码、不弹重输框、不计失败次数）；原生把「截止时间到且热点可见」单独报 `timeout`；Dart 超时文案改为「系统确认框未确认或相机无响应」，等待中/失败文案补「提示找不到设备时请先让相机开机」 | `devdocs/design/05-connection-experience-redesign.md` §16（真机时间线与验证） |
| D41 | 2027-01-01 | **拍照出错的定位与修复**：用户要求「写一个详细的计划，然后执行」，先取证再改代码。两层成因：①机身侧 S1/S2 回 `0x2001 OK` 但常不出片，须以 `0xD215` bit15 / `0xD249` 剩余张数为出片判据（D31/D38），且 `0xD295=1` 等状态会禁快门；②未提交代码 5 处缺陷会放大/伪装报错（暂停只停帧轮询未停 3.5s 保活与 `0xC203` 刷新、`onShutterReleased` 提前报「已拍摄」、`_confirmShot` 首探未强制全表且未读 `0xD215`、会话默认 `SessionMode.remoteControl` 偏离 A7C 2.03 实测 `OpenSession(1)`、状态值被 UI 3 行截断且 `[cap]` 被 ROM 吞）。改动：`pause(exclusive: true)` 抑制保活与事件刷新并在 `resume()` 补一次；三阶段反馈「快门已发出 · 正在确认出片…」→「已拍摄 · 正在取预览…」→预览完成；`0xD215`/`0xD249` 任一确认出片，首探 `changesOnly: false`，机身有阻塞态时不补发 `RequestOneShooting(0xD2C7)`；会话默认回 `SessionMode.ptp`；错误文案状态值前置 + `[cap]` 进 `CaptureController.captureLogs` / `LiveViewController.logs` 并在失败时屏幕显示最后一行 | `devdocs/design/09-capture-failure-diagnosis-and-fix.md`（详细计划）、`design/03` 检索留痕、`devdocs/README.md`；离线全绿（app 80 / protocol 149 / camera_platform 16 / replay 9 / device 5 / Python 23），`flutter build apk --debug` 通过并 `adb install -r` 装机（`lastUpdateTime 2027-01-01 02:18:34`）；真机清单待用户回填（§7） |
| D42 | 2027-01-01 | **相机连接设置页、50ni 顶栏与红/绿灯状态芯片**：用户先要计划、随后拍板「方案 A：底栏 4 项目（主页日后用于图片浏览）」并澄清「相机名称 = 日后手机端手工输入的用户备注名，与相机 `DeviceInfo.model` 无关」。改动：`home_shell.dart` 顶栏改壳级自绘（左上角 `50ni` + 紧邻 `ConnectionStatusChip`，复用 `phonekit` 配色不改基座），底栏 4 目的地「主页/相机/设置/常见问题」，原 `ConnectPage` 搬入「相机」页、主页改轻量概览并预留图片浏览区；新增 `connection_status_chip.dart`（红/绿灯 + 单行省略号名称 + 预留 `onSettingsTap`）；`ConnectionController` 新增 `cameraDisplayName`（V1 null）、`isCameraConnected`、`connectionLabel` 与 `reconnectLastCamera()`（直连记住的相机 SSID，跳过扫描，沿用 D37/D40 机制）；`l10n/tables.dart` 补短标签 | `devdocs/design/10-home-shell-and-connection-indicator.md`（详细计划与真机清单）、`design/03` 索引留痕、`devdocs/README.md`；`flutter analyze` 无问题、`flutter test` app **85/85** 全绿（新增状态灯/换 Wi-Fi 用例），`flutter build apk --debug` 通过并装机（`lastUpdateTime 2027-01-01 02:53:27`，启动无崩溃）；真机 5 条验收待用户回填（§7） |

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
| 单测数 | Dart 231（protocol 139 / protocol_replay 9 / device 5 / app 63 / plugin 15）+ Python 23（`tools/`） | ≥ 40（Dart）+ tools 保持全绿 | — |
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

### 2026-12-30 · D31 官方 App 请求级核对与快门修复首版（离线回归全绿，待真机验收）

- 背景：用户截图与 D31 现场一致（M 档静物、1809 张、正常取景画面、`0xD215=0x0000`、探测 28 次无预览 → 相机未出片）；外部只读参考目录已在 Windows 迁至 `G:\git\imedecode/`（另 `G:\git\phonekit` 与四个参考项目同级）。
- 官方 App（IED 7.8.6，`G:\git\imedecode/decompiled/sources/...`，只读协议事实，未拷代码）核对结论：
  - `Initializer.execute` 按 `mIsMtpEnabled` 二选一：`true` → `SDIO_OpenSession(0x9210, [1, functionMode])`（`0=REMOTE_CONTROL_MODE`），`false` → `OpenSession(0x1002, [1])`；`mIsMtpEnabled` 来自 `did.xml` 的 `MediaServerSupport == ENABLE`（`PtpIpCamera` 构造）。
  - 快门编码与我们一致：`SDIO_ControlDevice(0x9207, [controlCode])` + DataOut `u16 LE`（`Down=2`/`Up=1`），`StillShootMode` 在 ActionUp 时直接连发 `S2 Down → S2 Up → S1 Up`（无人为延时）；SonyCompanion 亦用 `160/80/40/60ms` 同序列 → 编码/时序不是首要嫌疑。
  - 官方遥控主画面走 **HTTP 连续流**（`mLiveviewUrl` → `LiveViewDownloader` / `ChunkedPermanentEeImageDownloader`），PTP `LiveViewStream`/`LiveViewGetter`（`GetObject 0xFFFFC002`）已实现但遥控模式并未启动；若启用须受 `0xD221 LiveViewStatus == 1` 门控且同时仅一条在途请求（`addUniqueOperation`）。
  - `DevicePropertyUpdater` 监听全部事件并用 `0x9209 [1]` 增量刷新；`PostViewStream` 仅在 `0xD215 bit15` 置位时拉 `GetObjectInfo(0xFFFFC001)`，完成/取消发 `SDIO_FreeObjectHandle(0x920C)`。
- 代码修改（首版，未声称真机通过）：
  - `packages/protocol/lib/src/liveview/live_view_poller.dart` 增 `shouldFetch` 门控（不满足时等待 interval，不消耗错误预算），`test/live_view_test.dart` 补 1 用例。
  - `app/lib/data/live_view_controller.dart`：`socketSessionOpener` 默认改用 `SessionMode.remoteControl`（`SDIO_OpenSession(1,0)`）并在 `SessionException` 时回退 `ptp`；轮询器按 `0xD221 == 1` 门控；新增 `runWithPollingPaused<T>`。
  - `app/lib/data/capture_controller.dart` 增 `ExclusiveRunner? runExclusive`，包裹快门/录像控制序列；无 PostView 时文案改为「快门指令已发出，但未确认相机出片」，不再误报「已拍摄」；`live_view_page.dart` 默认工厂接入暂停钩子；`test/capture_controller_test.dart` 补 1 用例。
  - `docs/spec/07` §2 撤回 D30 错误结论，改为官方 `0xD215` 事件驱动事实。
- 验证状态：离线回归全绿（见下一条流水），debug APK 已构建，待真机验收：① `SDIO_OpenSession(1,0)` 能否握手并与快门生效；② 暂停轮询后按快门是否出片；③ `0xD215`/PostView 是否随出片置位。

### 2026-12-30 · Windows 本机工具链就绪与离线回归 / debug APK 构建

- Flutter `3.27.0`（Dart `3.6.0`，与 `AGENTS.md` §8 一致）已装到 `G:\git\flutter`（腾讯镜像多线程下载，SHA256 与官方发布表一致）；另保留 `G:\git\flutter-3.50.4` 供参考，但 3.50.4 会将 `material.dart` 标为 deprecated 并造成 lockfile 漂移，项目回归以 3.27.0 为准。
- Android SDK `C:\Users\edo\android-sdk`：platforms 34/35/36、build-tools 28.0.3/34.0.0/35.0.0、platform-tools 37.0.3，licenses 已接受；JDK 17 `C:\Program Files\Microsoft\jdk-17.0.14.7-hotspot`；用户级 PATH / `FLUTTER_ROOT` / `ANDROID_HOME` / `JAVA_HOME` / `FLUTTER_STORAGE_BASE_URL` / `PUB_HOSTED_URL` 已配置。
- Gradle 8.9 发行包从华为镜像补齐到 wrapper 缓存（腾讯镜像 `gradle-8.9-all.zip` 返回反爬 JS 页）；`C:\Users\edo\.gradle\init.gradle` 在 settings 级注入国内 Maven 镜像（Flutter included build 为 `FAIL_ON_PROJECT_REPOS`，不能在项目级加仓库），未改动任何项目构建脚本。
- 回归：`protocol` 135/135、`app` 40/40，`dart analyze`/`flutter analyze` 均无问题；`flutter build apk --debug` 成功产出 `app/build/app/outputs/flutter-apk/app-debug.apk`（184 MB）。`app/pubspec.lock` 因国内 pub 镜像产生的 URL 漂移已还原，工作区仅保留 D31 修复相关改动。
- 真机：`adb devices` 已见 `ALHUVB2308002589`，当前 `unauthorized`，待用户允许 USB 调试后装机并按上述三项验 D31。

### 2026-12-30 · D31 第二轮真机日志：事务 tid 失步雪崩与取景退避修复

- 现象：`SDIO_OpenSession(1,0)` 被 A7C 拒绝（`OperationNotSupported`）后自动回退 `OpenSession(1)` 正常；33ms 高频 `GetObject(0xFFFFC002)` 多次 `AccessDenied (0x200f)` 并出现一次 5s 超时，随后相机迟到的旧 tid 响应（173/174/175…）打中后续每一条事务，连锁报「响应 tid 不匹配：期望 176，实际 173」，S1 半按被误判 `0x2004`，取景轮询 15 次失败停止。快门指令实际并未执行到，非快门编码/时序问题。
- 修复：`TransactionEngine` 跳过 `tid < 当前 tid` 的迟到旧事务响应与数据帧（未来 tid 仍严格报错）；`LiveViewPoller` 增瞬态错误退避（200ms），`AccessDenied`/超时/旧 tid 错位不消耗致命错误预算；`LiveViewController` 取景轮询 33ms → 66ms 并将迟到/错位诊断输出到 logcat；补 2 个离线用例。
- 验证：`protocol` 137/137、`app` 40/40，`dart analyze`/`flutter analyze` 无问题；debug APK 已装机并重启 App，待用户再次按快门复测。

### 2026-12-30 · 连接页「重新探测」与「检测相机 Wi-Fi」合并为一键探测

- 现场：用户反馈两项都找不到相机。adb 实证：手机连在家用 Wi-Fi `he`（192.168.2.209），`cmd wifi list-scan-results` 为空，系统中只有 `DIRECT-auE1:ILCE-7C` 的历史配置（12-29 连过），即相机当前未发热点；同时 Android 对已连接 SSID 不会出现在扫描结果中，原先「已连相机热点却点检测 Wi-Fi」会误报未发现。
- 改动：`ConnectionController.probeCamera()` 合并 prepare + discover + scanWifi（先在当前链路探测，未果再扫热点），空结果给出「开启『使用智能手机控制』并停在等待连接界面」提示；连接页两按钮合并为「一键探测相机」（`probe-camera-button`），保留「指定 Wi-Fi」手动入口；中英词条与提示同步；`CameraPlatformPlugin.scanWifiNetworks` 改为 `startScan()` 成功后等待 `SCAN_WAIT_MS=1500ms` 再读结果，避免旧缓存掩盖刚开启的相机热点（仅在扫描被节流时回退缓存）。
- 验证：`app` 44/44（+4 个一键探测用例）、`camera_platform` 7/7，analyze 无问题；debug APK 已重建并装机，待真机确认相机开启热点后一键探测与 D31 快门复测。

### 2026-12-30 · D31 真机突破：首张出片成功，定位连续拍摄卡在漏发 `SDIO_FreeObjectHandle (0x920C)`

- 真机日志：tid 失步已消失，S1/S2 全链路返回 `0x2001`；第一张 `PostView 探测 #5` 拿到 `DSC08082.JPG (635909 B)` 并下载成功，相机剩余张数 `1808 → 1807`。紧接着第二张 `S2 响应 0x2001` 但 35 次探测 `GetObjectInfo(0xFFFFC001)` 全空、`0xD215=0x0000`，相机内确实没有第二张（剩余张数未再变化）。
- 官方 App 核对（`imedecode` 只读）：`PostViewStream` 由 `0xD215` bit15 事件驱动，`GetObjectInfo(0xFFFFC001)` → `GetPartialObject` 下载完成后**必发 `SDIO_FreeObjectHandle (0x920C)`**（无参数、无 DataOut，见 `FreeObjectHandleState.java`）释放临时对象句柄，之后才允许下一张 PostView 生成；我方此前取完 PostView 未释放句柄，导致第一张成功后第二张卡死。
- 修复：`SdioOperationCode.sdioFreeObjectHandle = 0x920C`、`CaptureSession.freeObjectHandle()` 与 `CameraSession` 实现；`PostViewClient` 在预览下载成功与探测超时后均调用 `_releaseHandle`（容错：相机拒绝/异常仅记日志，不影响拍摄结果）；补 3 处离线断言与 1 个「0x920C 被拒仍成功」用例。
- 验证：`protocol` 138/138、`app` 44/44，`dart analyze`/`flutter analyze` 无问题；debug APK 已重建装机，待真机连续拍摄两张确认（重点看日志是否出现 `PostView 句柄已释放（0x920C）`、第二张是否出片）。

### 2026-12-30 · D31 修正：`0x920C` 假设被真机证伪，转长半按 + `RequestOneShooting` 备选触发 + 状态诊断

- 真机复测：`0x920C` 返回 OK（`PostView 句柄已释放`），但连第一张也未出片（剩余张数仍 1807，35 次探测全空、`0xD215=0x0000`），故上一条「漏发 0x920C 导致连续拍摄卡死」的结论**不成立**；`0x920C` 保留为与官方对齐的正确清理步骤，但不再是根因假设。
- 新假设：官方 `StillShootMode` 是按住 S1 直到抬手（无人为延时），我方固定 160ms 半按可能在 AF 未合焦时即发 S2，导致相机接受事务（`0x2001`）但不执行拍摄，表现为时好时坏；此外需排除相机端已不在「使用智能手机控制」可拍摄状态。
- 改动：`ShootingController.halfPressHold` 160ms → 900ms；S2 释放后主动 `refreshProperties(changesOnly: true)` 并输出 `focusIndication(0xD213)` / `shootingFileInfo(0xD215)` / `disableIndication(0xD21A)` / `liveViewStatus(0xD221)` / `operatingMode(0xD228)` / `mediaSlot1Status(0xD248)` / `remoteControlRestrictionStatus(0xD264)` 诊断行；S1/S2 无预览时自动补发一次 `RequestOneShooting(0xD2C7)` Down/Up 并再探测 6s（可用 `fallbackRequestOneShooting: false` 关闭）；+1 离线用例。
- 验证：`protocol` 139/139、`app` 44/44，analyze 无问题；debug APK 已构建装机，待真机复测并读回诊断行。

### 2026-12-30 · 连接体验：Wi-Fi 静默连接 + 密码记忆（免 Android 系统确认框）

- 用户要求：① 连接相机 Wi-Fi 不再出现 Android 系统「是否连接到此网络」二次确认；② 记住 Wi-Fi 密码，下次优先使用，失败再询问。
- 原生 `CameraPlatformPlugin.kt`：`requestCameraNetwork` 改为三级路径——当前已连目标 SSID 直接绑定 → Android 10+ `WifiNetworkSuggestion` 静默连接（最多等 8s，无系统确认弹窗，首次可能仅发被动通知）→ 超时/不可用时 `removeNetworkSuggestions` 并回退 `WifiNetworkSpecifier`（系统确认框兜底）。新增 `readWifiPassword` / `saveWifiPassword` / `clearWifiPassword`，以 `wifi_password:<SSID>` 存入既有 `SharedPreferences`。
- App 层：`CameraPlatform` 暴露密码存取；新增 `WifiPasswordStore` 与 `CameraPlatformWifiPasswordStore`（无通道时优雅降级）；`ConnectionController.joinWifi` 成功后保存密码（开放网络存空串，区别于未记录的 `null`），提供 `readWifiPassword`/`forgetWifiPassword`；`ConnectPage._connectToWifi` 有记录密码时直接连接、不弹任何确认框，连接失败则清除旧密码并弹窗重新询问；中英提示词条同步。
- 验证：`camera_platform` 8/8、`app` 47/47（共 +3 用例），analyze 无问题；debug APK 已构建覆盖安装并重启 App，待真机验证静默连接是否完全避开系统确认框（首次添加 suggestion 时 Android 可能只发被动通知，而非阻塞对话框）。

### 2026-12-30 · 连接体验修正：彻底移除 Android 系统确认框（`WifiNetworkSuggestion` 静默假设被证伪）

- 真机反馈：荣耀 Android 12（SDK 31）上点热点后下方仍弹出系统询问。`adb shell dumpsys wifi` 实证 `mUserApprovalSuggestionAppUiUserReaction: is_dialog: true / user_action: 1,3` —— `addNetworkSuggestions` 本身会弹一次性批准对话框；且上一版 8s 超时 `removeNetworkSuggestions` 后回退 `WifiNetworkSpecifier`，又弹第二个底部确认框，形成双重弹窗。
- 改动：`CameraPlatformPlugin.kt` 彻底删除 `requestViaSpecifier`（连带 `requestCallback` / `releaseRequestCallback`）；`requestCameraNetwork` 改为 ① 已连目标 SSID 直接绑定 → ② `tryEnableSavedNetwork` 复用系统已保存配置（`configuredNetworks` + `enableNetwork`，静默；系统内已有 `DIRECT-auE1:ILCE-7C` NetId 9）→ ③ 仅当 ② 失败时 `registerSuggestionOnce` 注册一次 suggestion 且**不再超时移除**（避免反复触发批准对话框），用 `suggestion_ssid` / `suggestion_password` 持久化 → ④ 250ms 轮询 `currentWifiSsid()` 直到 `timeoutMs`，超时只返回 false，永不请求系统对话框。新增 `Log.d("CameraPlatform", "camera wifi: …")` 路径诊断。
- Dart 层：`CameraPlatform.requestCameraNetwork` 文档对齐；`ConnectionController.joinWifi` 失败文案改为「未能自动连接相机 Wi-Fi：请确认相机热点已开启，或在系统 Wi-Fi 设置中选择该热点后重试」。
- 验证：`camera_platform` 8/8、`app` 47/47，analyze 无问题；`flutter build apk --debug` 成功（Kotlin 编译通过），APK 已覆盖安装并重启。真机待验：开相机热点 → 点「一键探测相机」→ 点热点，确认下方系统询问不再出现；`adb logcat -s CameraPlatform` 可读 `savedEnabled` / `suggestionAdded` / `connected` 路径，`dumpsys wifi` 的 `is_dialog` 计数（基线 2 条）不应再增加。

### 2026-12-30 · 连接回归：「热点已开启」提示误导，根因是 suggestion 只注册一次的短路

- 用户反馈「连不上，提示确认热点已开启，但实际上已经开启了」。真机取证：`run-as` 读到 App prefs 为 `suggestion_ssid=DIRECT-auE1:ILCE-7C` / `suggestion_password=fUp6T9me`，且**无 `wifi_password:` 键**（说明 `joinWifi` 从未成功）；`dumpsys wifi` 里 `WifiNetworkSuggestionsManager` 的活跃 suggestion 却是 `SSID=DI1776D531`（wpa2-psk，`cuid=1000` 的旧系统配置 NetId 9），`configKey="DIRECT-auE1:ILCE-7C"` 在 `23:47` 反复 `NETWORK_SELECTION_DISABLED_BY_WRONG_PASSWORD` / `REASON_WRONG_PASSWORD`，`00:14` 的连接尝试 `AUTHENTICATION_FAILURE_EVENT` 后回落到家里 Wi-Fi `he`。新版 APK 装机后的时段**完全没有 Wi-Fi 状态机事件**，即 `registerSuggestionOnce` 因 prefs 未变直接返回 false，App 一次 `addNetworkSuggestions` 都没调用，只空等 20s 超时 → 误报「确认热点已开启」。
- 改动（`CameraPlatformPlugin.kt`）：`registerSuggestionOnce` 改为 `refreshSuggestion`，**每次** `requestCameraNetwork` 都 `addNetworkSuggestions` 覆盖该 App 的 suggestion 集合（Android 12 的一次性批准是 per-app，重复 add 不会重新弹框；remove 全部或回退 specifier 才会），随后 `startScan()` 触发系统 nominator 重新评估；超时用 `isSsidVisible` 区分 `hotspot_missing`（热点不可见）与 `join_failed`（热点可见但没切过去，多为密码/旧配置）。日志输出 `savedEnabled` / `suggestionStatus` / `visible` / `current`。
- Dart 层：`requestCameraNetwork` 返回 `CameraNetworkJoinOutcome`（`ok` + `WifiJoinFailure`），兼容旧版 bool 返回；`ConnectionController` 记录 `lastWifiJoinFailure`，`join_failed` 时主动清除已存密码，失败文案按原因分流（不再一律让用户去开热点）；`ConnectPage._joinAndConnect` 在 `join_failed` 时清密码并弹框重问密码，弹框文案改为「连接失败，请重新输入相机屏幕上显示的密码」。
- 验证：`camera_platform` 9/9（+1 reason 映射用例）、`app` 47/47、`protocol` 139/139，`flutter analyze` 无问题；`flutter build apk --debug` 成功，APK 已覆盖安装（00:55）并重启 App，无崩溃。真机待验：开热点 → 点「一键探测相机」→ 点热点（必要时输密码），观察 `adb logcat -s CameraPlatform` 是否出现 `suggestionStatus=0` 与 `connected`，以及 `dumpsys wifi` 的 suggestion 是否变成 `DIRECT-auE1:ILCE-7C`。

### 2026-12-30 · 协作规则：功能开发前先查参考项目经验

- 用户要求「在 agent 里加入每个功能开发前，优先从其它参考项目查找经验」，已写入 `AGENTS.md`：§5 工作流程新增步骤 2（先检索参考项目、命中或未命中都要留痕，且纳入 DoD），后续步骤顺延；新增 §7.2 列出 Windows 工作区实际只读目录（`G:\git\imedecode`、`SonyCompanion`、`a7c_custom_lut`、`a7c-lut-studio`、`sevensee`、`phonekit`）与建议检索顺序；§9 补「不要跳过检索直接凭猜测从零设计」。
- 仍受 §2.1 clean-room 与 §7.1 GPL-3.0 红线约束：只借协议事实与思路、不复制源码/资源/注释，`sevensee` 等许可未核实的项目不得引入 `docs/spec/`。纯文档规则变更，无代码/测试影响。

### 2026-12-30 · 按新规则做参考项目定向检索：D31 快门找到可落地答案

- 用户要求「基于上面出现过的问题，在这些项目中寻找是否有答案」，按 `AGENTS.md` §5 步骤 2 检索 `G:\git\{imedecode,SonyCompanion,a7c-lut-studio,a7c_custom_lut,sevensee,phonekit}`，结论留痕 `devdocs/design/03-external-reference-notes.md` 新增「针对已出现问题的定向检索」一节（问题 × 来源 × 事实 × 核实状态）。
- **命中且三方一致**：D31「S2 0x2001 但不出片」应按 `focusIndication(0xD213)` 等合焦而非固定半按延时 —— SC `SonyRemoteSession.pulseS1FocusLocked`（S1 Down 后 220ms + 每 110ms 读 `0x9209`，命中 2/5/6 抬 S1，上限 650ms）与官方 `EnumFocusIndication` 枚举（2=AF-S 合焦锁定 / 5=AF-C 跟踪 / 6=AF-C 合焦）、`StillShootMode`（ActionDown 按住 S1、ActionUp 发 S2 并释放）一致；本仓库现为 `halfPressHold=900ms` 盲等，S2 后已打印 `0xD213` 诊断行但未用于决策。另有 `0x9212` 会让机身进入「导入中」并禁用快门（SC 文档），列为真机排查项。
- **部分命中**：SC 单线程 actor + 15 次错误预算、ALS `onUnavailable` 区分密码/热点/取消授权，与本仓库 `TransactionEngine`/`LiveViewPoller`/`hotspot_missing`+`join_failed` 分流思路独立一致。ALS `ACTION_WIFI_ADD_NETWORKS`（一次性系统保存后 `enableNetwork` 静默复用）与扫码 `W01:`/`WIFI:` 直给密码为候选；ALS 明确不持久化 Wi-Fi 密码，与用户要求相反，登记为隐私对照。
- **未命中**：tid 迟到响应雪崩（参考项目无显式旧 tid 忽略逻辑）、Wi-Fi「完全无系统确认框」（SC/ALS 均用 `WifiNetworkSpecifier` 并接受确认框）。纯检索与文档留痕，未改任何代码/测试；是否实施 `0xD213` 门控待用户决定。

### 2026-12-30 · 攻坚计划 + Wi-Fi「输入密码仍连不上」根因与一次性入网兜底

- 用户要求「先写一个计划，然后现在有个问题，我输入了 wifi 密码还是连不上相机」。计划写入 `devdocs/IMPLEMENTATION_PLAN.md` §11（不修订 M0–M7 冻结范围）：§11.1 按新规则留痕来源与核实状态，§11.2 排 P0 连接阻塞 → P1 D31 合焦门控 → P2 `0x9212` 机身锁 → P3 诊断可观测性 → P4 真机回归，§11.3 记诊断证据。
- **根因（真机取证）**：`dumpsys wifi` 显示 `current SSID(s): {iface=wlan0, ssid="he"}`；扫描结果含 `"DIRECT-auE1:ILCE-7C"` 但 `ConnectAttempt: 0`；`01:02:16` 新增 `configKey="DIRECT-auE1:ILCE-7C"WPA_PSK_dev.fiftyni.image--1--1`（`refreshSuggestion` 已执行、用户密码已送达系统），但 `WifiClientModeImpl` 在 01:02 后无任何 `CMD_START_CONNECT`。结论：**不是密码错、不是热点没开**，是 Android 12 的 `WifiNetworkSuggestion` 只是候选，系统不愿从有互联网的家 Wi-Fi 切到无互联网相机热点；参考项目 ALS/SC 用 `WifiNetworkSpecifier`（弹确认框）正为此。另发现荣耀 ROM 吞第三方 `Log.d`（`CameraPlatform` tag 全 buffer 0 条），故把诊断字段随 `joinOutcome.detail` 回传 Dart 并显示在失败文案。
- **改动**：`CameraPlatformPlugin.kt` 新增 `openWifiAddNetworks`（`ACTION_WIFI_ADD_NETWORKS` 一次性系统入网，失败回退 `ACTION_WIFI_SETTINGS`）、`joinOutcome` 加 `detail`；`camera_platform.dart`/`network_bridge.dart`/`connection_controller.dart`/`connect_page.dart` 逐层透传，失败弹框新增「在系统设置登记一次」入口（默认静默路径不变、无每次确认框）；`app/lib/l10n/tables.dart` 补英文。实测本机 `Settings$WifiAddActivity` 为 `exported=false`，`am start` 抛 `SecurityException ... not exported from uid 1000`，故实际走 Wi-Fi 设置页、由用户手动选一次热点，之后系统按普通已保存网络自动连回。
- 回归：`camera_platform` 11/11、`app` 49/49、`protocol` 139/139，`flutter analyze` 无问题；debug APK 于 17:35 构建并两次覆盖安装（末次 01:36 设备时间），已启动无崩溃。**待用户实机确认**：开热点 → 点热点 → 输入密码 → 若仍连不上，点「在系统设置登记一次」在系统 Wi-Fi 设置里选一次热点并输密码 → 返回点「一键探测相机」。之后才进行 P1（0xD213 合焦门控）。

### 2026-12-30 · 用户接受系统确认框，恢复 `WifiNetworkSpecifier` 主路径

- 用户复测反馈「不行，还是连不上，你恢复 WifiNetworkSpecifier试试」。`01:42:14` 系统日志显示 App 触发 `ACTION_WIFI_ADD_NETWORKS` 被 `Permission Denial ... not exported from uid 1000` 拒绝（回退 Wi-Fi 设置页后用户停留 18s 返回），`dumpsys wifi` 当前 `current SSID` 仍为 `he`；静默路径与一次性入网引导两条均告失败，故此前的「无系统确认框」取舍被用户主动放弃。
- 按 `AGENTS.md` §5 步骤 2 检索并留痕：SC `requestWifiDirectNetwork`（`addTransportType(WIFI)` + `removeCapability(INTERNET)` + `setNetworkSpecifier` + 20s 超时 + `onAvailable` 绑定）、ALS `releaseCameraWifi`（callback 必须保持注册，注销即断开相机网络）与 `applyPreferredBand`（5GHz 严格匹配需回退，A7C 热点在 2.4GHz 故不限频段）、本仓库 `HEAD` 原始 `requestCameraNetwork` 实现。不可借鉴：ALS 的 `WifiConfiguration` 直连（Android 10+ 受限）。
- `CameraPlatformPlugin.kt`：主路径改为「已连目标 SSID 直绑 → `tryEnableSavedNetwork` → `requestViaSpecifier`」；`onAvailable` 绑定进程并**保留 callback**，`onUnavailable` 按 `isSsidVisible` 返回 `join_failed`/`hotspot_missing`；`joinOutcome.detail` 改带 `specifier=1 saved=... visible=... current=...`。删除 `refreshSuggestion`/`triggerRescan`/`waitForCameraWifi` 及相关常量与 `SystemClock` import（suggestion 路径整体退役），`SilentWifiRequest.pollRunnable` 改为可空以承载 specifier callback。`openWifiAddNetworks` 保留为可选兜底。
- Dart 侧：`camera_platform.dart` 注释改为说明确认框取舍；`connection_controller.dart` 的 `joinFailed` 文案改为「请确认系统弹出的连接确认框已选择连接，或重新输入相机屏幕上的密码」；`connect_page.dart` 重试弹框文案、`app/lib/l10n/tables.dart` 英文词条与 `widget_test.dart` 断言同步。
- 回归：`camera_platform` 11/11、`app` 49/49、`flutter analyze` 无问题；debug APK 17:47 构建（`classes*.dex` 已校验含 `requestViaSpecifier` / `WifiNetworkSpecifier$Builder`）并覆盖安装、启动无崩溃。用户 18:18 复测反馈「成功连接了，但点击拍摄一直在转圈」——连接已通，转圈根因见下条流水。

### 2026-12-30 · 修复 specifier 请求被框架超时释放导致的「拍摄一直转圈」

- 现场取证：`screencap` 显示实时取景画面与参数栏正常、仅快门按钮 spinner；`dumpsys wifi` 时间线 `02:16:32.295` 相机热点 `DIRECT-auE1:ILCE-7C` 置 `NETWORK_SELECTION_ENABLED` → `02:16:42.440` 家 Wi-Fi `he` 置 enabled（相机网络仅存活 ~10s）；`dumpsys connectivity` 中 `NetworkRequest 2396`（`Specifier ... LITERAL: DIRECT-auE1:ILCE-7C`）仍注册但 `activeRequest: null`，`02:16:32.473 ACQUIRE for [198 WIFI]`；当前 `current SSID(s): {iface=wlan0,ssid="he"}`、`wlan0=192.168.2.209/24`、`/proc/net/tcp` 无 15740(0x3D7C) 连接且 uid 10244 仅余本地监听 —— PTP/IP socket 已死，画面与参数是缓存。
- 根因：`cm.requestNetwork(request, callback, timeoutMs)` 三参重载由框架在超时后释放请求（即便 `onAvailable` 已触发），系统随即拆除无互联网相机热点并回落到 `he`；此后 `captureStill()` 每个事务按 `CameraSession.timeout=5s` 逐个超时（S1/S2/释放/属性刷新/PostView/备选 `RequestOneShooting`），累计约 1 分钟，故一直转圈。荣耀 ROM 吞第三方 `Log.d` 与 `I/flutter`（`--pid=29994` 无业务日志），只能靠系统侧证据链定位。
- 按 `AGENTS.md` §5/§7.2 核对来源：SC `CameraConnectionController.kt:593` 用**无 timeout 重载** `cm.requestNetwork(request, callback)`（可借鉴）；ALS `MainActivity.java:501` 用 `only5g ? 15000 : 40000` 三参重载，属短时登记用法（不可借鉴）；ALS `releaseCameraWifi` 的「callback 常驻」注释与此一致。已留痕至 `IMPLEMENTATION_PLAN.md` §11.4。
- 改动：`CameraPlatformPlugin.kt` 的 `requestViaSpecifier` 改用无 timeout 重载，自管 `mainHandler.postDelayed` 超时（仅未 `onAvailable` 时 `releaseSilentRequest()` 并返回 `hotspot_missing`/`join_failed`）；`onAvailable` 只 `cancelRequestTimeout()`、保留 callback；新增 `cancelRequestTimeout()`，注释同步。 `app/lib/data/capture_controller.dart` 新增可配置 `captureTimeout=30s`（`_exclusive(...).timeout(captureTimeout)`）与 `TimeoutException` 分支文案「拍摄超时：相机网络可能已断开，请重新连接相机 Wi-Fi 后重试」；`app/test/capture_controller_test.dart` 新增挂起序列测试（`_neverRun`）。
- 回归：`protocol` 139/139、`app` 50/50、`camera_platform` 11/11、`flutter analyze` 无问题；debug APK 18:27 构建（dex 已校验含 `cancelRequestTimeout` / `requestViaSpecifier` / `WifiNetworkSpecifier$Builder`）并覆盖安装、启动无崩溃。**待用户实机确认**：重新连热点（系统确认框选连接）→ 保持 1 分钟以上确认 `current SSID` 未回落 `he` → 点拍摄能出片或明确报错。确认后按计划进入 P1（`0xD213` 合焦门控）。


### 2026-12-30 · 系统 2 分钟后回收相机网络：加掉线自动抢回 + 取景会话自动重建

- 用户 02:57 反馈「过一段时间掉了，提示取景失败」。`screencap` 显示实时取景页黑屏、中央 `取景失败：连接命令通道：SocketException: Connection timed out, host: 192.168.122.1, port: 15740`，底部参数全 `--`（App 掉线后尝试重开命令通道失败）。
- 时间线：`02:53:48.771` 注册 `NetworkRequest 2456`（specifier）、`02:53:48.669 ACQUIRE for [207 WIFI]`、`02:53:52.825` 连上相机热点 → **`02:55:56.289` 系统开始切回 `he`**（`connectedStateTransition isEntering=false`、`handleConnectionStateChanged state=transitioning`），`02:55:57.866 he NETWORK_SELECTION_ENABLED`，约 124 秒；当前 `current SSID: he`、`wlan0=192.168.2.209/24`、`/proc/net/tcp` 无 15740。上一版修复把 10 秒延长到约 2 分钟，说明无 timeout 重载生效，但框架仍会回收。
- 关键状态：`dumpsys wifi` 中 `WifiNetworkFactory: mActiveSpecificNetworkRequest null`（我们的 2456 仍 `requested=true`）、`mUserApprovedAccessPointMap {dev.fiftyni.image=[AccessPoint: DIRECT-auE1:ILCE-7C, 76:7a:90:0c:cf:81, 2]}`（**用户批准按 App+AP 持久保留**，重复同一 specifier 请求不应再弹框）；`dumpsys connectivity` 中相机网络 207 已消失，只剩 `network{210}` = `he`（`Score 60 ... VALIDATED`）。故不是密码/热点/App 注销 callback，而是 ROM 把无互联网 specifier 网络回收后回落到有互联网的家 Wi-Fi。
- 改动（native）：`CameraPlatformPlugin.kt` 保存 `cameraSsid`/`cameraPassword`，`requestViaSpecifier` 的 `result` 改为可空（空 = 静默重连）；`onLost` 触发 `scheduleReacquire()`（1.5s 延迟、最多 5 次，用同一已批准 specifier 重新 `requestNetwork`），`onUnavailable`/超时在静默模式下继续重试，`onAvailable` 清零计数；新增 `cancelReacquire()`，`unbindProcessNetwork`/`onDetachedFromEngine` 清理。
- 改动（Dart）：`live_view_controller.dart` 在 `onFatal` 后 `_scheduleRecovery()`，带 0.5→8s 退避自动 `reconnect()` 重建 PTP 会话；保存 `_host`/`_port`、`_disposed` 与恢复 Timer，`close()`/`dispose()` 取消。`app/test/live_view_test.dart` 新增「poller 耗尽错误预算后自动重开会话」测试。
- 回归：`app` 51/51、`camera_platform` 11/11、`flutter analyze` 无问题；debug APK 03:0x 构建（dex 已校验含 `scheduleReacquire`/`re-acquiring`/`MAX_REACQUIRE_ATTEMPTS`）并覆盖安装、启动无崩溃。**待用户实机确认**：连上后保持数分钟，观察 2 分钟节点是否自动抢回相机热点且取景恢复（允许短暂黑屏），以及是否不再弹系统确认框。见 `IMPLEMENTATION_PLAN.md` §11.5。


### 2026-12-31 · 相机侧「常时连接」检索 + 分层保活（1–4 全执行）

- 用户「1-4 都要执行。不过在此之前，相机本身有没有防止关闭 wifi 的功能？我看他不活跃一会就会关闭，我需要在 app 活跃时阻止这个」。按 §5 步骤 2 定向检索并留痕 `design/03-external-reference-notes.md`：官方 `imedecode` 的 `EnumWiFiPowerOffEnableStatus`(0xD296) 取值 DISABLE=0/ENABLE=1/UNDEFINED=255，`WiFiOffCommandUtil.sendWifiOffCommand` 在 `!= ENABLE` 时提示「常時接続がONです。」且拒绝发 `0xD2E8` 断电命令；**官方只读不写**，该属性是机身菜单项（可写性待实测）。SC 文档有 `0xCC08 WIFI_ON`、`0xCC09 CAMERA_STATUS` 与 idle polling 3.5s；ALS 明确 A7C 无 CC08/CC09、CC02 被 `0x90` 拒绝，BLE 唤醒对本机型不可借鉴。本仓库早已有 `0xD296` 常量但全仓未引用。
- 真机判别：`03:14–03:19` 时 `current SSID: he`，但扫描结果中 `DIRECT-auE1:ILCE-7C` 仍在（LastRssi -60、ConnectAttempt 0），且 `03:14:47 Ignoring network selection disabled SSID`；说明**这次是手机侧切走，相机热点当时还开着**，相机侧自动关闭是失去客户端后的次级现象。另 `03:12:42 NetworkRequestDialogActivity` 证伪「批准持久、重复请求不再弹框」的旧判断。
- ① `CameraPlatformPlugin.kt` 连上后 acquire `WifiLock(WIFI_MODE_FULL_LOW_LATENCY)`，解绑/引擎分离 release；② 新增 4s 网络状态哨兵，仅在 `currentWifiSsid() != cameraSsid` 时 `scheduleReacquire()`，健康时不重发请求以免反复弹框，连上状态清零 `reacquireAttempts`；③ 保留 §11.5 兜底；④ `joinOutcome.detail` 增加 `lease=`（`dhcpInfo.leaseDuration`）与 `wifiLock=`，供下次掉线验证/排除 120s DHCP 租约假设。
- 相机侧新增：`LiveViewController.keepAliveInterval=3.5s` 周期性 `refreshProperties()` 保持 PTP 会话活跃，读 `0xD296` 暴露 `alwaysConnected`（true=机身常时连接开启），OFF 时日志提示去机身菜单开启；不写 0xD296、不发 0xD2E8。`app/test/live_view_test.dart` 新增 keep-alive 与 0xD296 读取/关闭后停表测试。
- 回归 `protocol` 139/139、`app` 52/52、`camera_platform` 11/11、`flutter analyze` 无问题；debug APK 构建并覆盖安装、启动无崩溃（dex 校验含 `acquireWifiLock`/`startNetworkSentinel`/`SENTINEL_INTERVAL_MS`/`dhcpLeaseSeconds`）。见 `IMPLEMENTATION_PLAN.md` §11.6。**待用户实机确认**：数分钟长连、2 分钟节点自动抢回、失败文案中的 `lease` 值、相机 LCD 是否还自动结束连接。

### 2026-12-31 · `0xD296`/`0xD2E8` 出处溯源 + Sony 官方 API 资料存档

- 用户追问「这个指令哪里来的、官方是否有 API 资料」。核实出处链并留痕 `design/03-external-reference-notes.md` 新小节：`imedecode/decompiled/sources/.../EnumDevicePropCode.java:145` 的 `WiFiPowerOffEnableStatus(53910, "WiFi Power OFF Enable Status")` = `0xD296`、`EnumControlCode.java:36` 的 `WiFiPowerOff(53992)` = `0xD2E8`；`EnumWiFiPowerOffEnableStatus.java` 定义 `DISABLE=0/ENABLE=1/UNDEFINED=255`（ENABLE=允许断电，即机身「常時接続」关）；`WiFiOffCommandUtil.java` 只读该属性来决定是否允许下发 `0xD2E8`，**官方从不写它**。本仓库常量见 `device_property_code.dart:129/375`，本轮新增读取见 `live_view_controller.dart:166-168,344-355`。
- 官方资料核查：Sony 有 Camera Remote SDK 2.02.00（高层 C++ API，ILCE-7C 在列）、Camera Remote Command 2.02.00（`SDIO_*` 命令语义，2024.1.0 起支持 PTP-IP，ILCE-7C 在列）、Camera Remote API beta v2.40（HTTP/JSON，A7C 不在列）三套；**均无 `0x92xx`/`0xD2xx` 原生码表的公开规范**。Command Reference 需选地区 + 同意许可 + 登记表发放，无静态直链，`pro.sony` 下载页本机 `Access Denied`，本次未取得。
- 已下载 4 份官方 PDF 存入 `docs/sony-official/`（Camera Remote API beta v2.40 API Reference、Camera Remote SDK 1.05.00 的 API Reference / Readme / RemoteSampleApp_IM），新增该目录 README 记录来源 URL、SHA-256、许可边界（仅本地参考、不随文档站发布）、官方资料全景与 Command Reference 补齐步骤；同步 `docs/README.md` 与根 `README.md` 索引。解压检索全部 PDF 流，`D296`/`0xD2E8`/`SDIO_`/`0x9207` 均无命中，反证码值非来自官方公开文档。
- 结论：`0xD296` 是 clean-room 只读枚举表得到的协议事实（机身菜单状态镜像），不是官方 API 指令；相机侧保活仍维持 §11.6 方案（3.5s PTP 会话活动 + 只读 `0xD296` 提示），不写该属性、不发 `0xD2E8`。

### 2026-12-31 · 官方 PDF 转 Markdown + 建立索引

- 用户要求「将这些 PDF 文件的内容转为 MD 文件，然后做一个索引」。安装 PyMuPDF（MuPDF 1.28.7）做文本提取，4 份 PDF 全部转为 `docs/sony-official/md/*.md`（286 + 169 + 45 + 12 页，共约 572 KB 文本），并生成 `docs/sony-official/INDEX.md` 与 `md/_manifest.json`。
- 转换规则：按 PDF block 阅读顺序输出（块内按坐标排序）；大字号短行转标题（各文档按字号体系设阈值 12/16/24）；连续小字号行合并为代码块并保留缩进；过滤重复页眉页脚与纯页码（限定 9.5–11pt 且排除 `{`/`"` 等代码符号，避免误伤 JSON 示例）；每页插 `<a id="page-N"></a>`，PDF 书签生成文件开头「目录」并链接 `#page-N`；自动标签书签（如「スライド番号 N」、重复的 `Sony Corporation.`）改用该页首个大字号标题。表格按原始逐行文本保留，未重建为 MD 表格。
- 索引 `INDEX.md`：文档总览表、12 条按主题速查（直达具体页锚点，如设备属性 p.61、LiveView p.41/70、快门 p.43、PTP-IP 配对 p.4–15、错误码 p.114/275）、各文档一级章节折叠目录、转换与保真说明、许可边界。校验 103 个链接全部有效，4 份 MD 内部目录无悬空锚点。
- 同步更新 `docs/sony-official/README.md`（新增「Markdown 转换与索引」节）、`docs/README.md` 与根 `README.md` 索引。转换脚本留在 workspace 根目录 `pdf2md.py` / `make_index.py`，未放入项目仓库。

### 2026-12-31 · 参考项目协议资料定向盘点

- 用户追问「从参考程序里能否找到参考协议相关的内容」。按 §5 步骤 2 对 `G:\git\` 6 个参考项目做关键词全库检索并留痕 `design/03-external-reference-notes.md` 新小节；结论是**官方 4 份 PDF 缺的原生码表，参考项目里有三档现成资料**：`imedecode/docs/PTP_IP_PROTOCOL.md`(381 行/12 章) + `ptpip_enums.json`(76 枚举/1139 项) 为规格与码表档；SonyCompanion `docs/PROTOCOLS_AND_HARDWARE.md`(264 行) + `core/ptp`(25 主源/15 单测) 为实现与实测档；ACL `phonelink/API.md`、ALS `CHANGELOG.md` 为 A7C BLE/DLNA/NFC/5GHz 旁路协议档。`sevensee`/`phonekit` 无 PTP/IP 协议内容。
- 定量核对：`ptpip_enums.json` 139 个属性码（含 120 个 `0xD2xx`）与 `packages/protocol/.../device_property_code.dart` **139/139 完全一致**；`docs/spec/` 7 篇已列全 16 个 `0x92xx` SDIO 操作、4 个 `0x923x`、31 控制码与 26 事件码表；代码层只用子集（`packets.dart` 25 常量含 8 个 `0x92xx`/4 控制码、`event_channel.dart` 11 事件码）。缺口性质为「有依据、未实现/未实测」。
- 新增 `devdocs/design/05-reference-protocol-inventory.md`：三档全景、文件级索引、码表覆盖率表、7 项可补清单（RemoteTransfer 四码、未实现 SDIO 操作码、其余 27 控制码、`0x9209` mode3 次级枚举、Picture Profile 整套 α6700 语义、事件/响应码完整分流、连接层实测坑）、与既有文档关系、红线与检索留痕；同步 `devdocs/README.md` 索引与 `AGENTS.md` §7.2 检索入口。未改动任何协议实现或测试。

### 2026-12-31 · 协议资料整体迁出至 `G:\git\sony-camera-protocol`

- 用户新建独立项目 `G:\git\sony-camera-protocol`，要求把协议参考资料全部重写、按功能性质分类、建立索引与代码地图；本轮按要求清理本仓库的重复文件并把入口指向那边。
- 迁出内容：`docs/spec/` 8 篇脱敏规格、`docs/sony-official/`（4 份官方 PDF + 4 份转写 MD + `INDEX.md`/`README.md`/`_manifest.json`）、`devdocs/design/05-reference-protocol-inventory.md`，共 20 个文件；已整体备份到会话工作区 `_backup_50ni-image-protocol-docs-20261231/`（不入库、不提交）。
- 新项目产物：12 篇分类文档 + `appendix-codes.md` 完整码表（76 类 / 1139 项）、`INDEX.md`（60+ 条主题速查、81 个锚点）、`CODE_MAP.md`、重写 `README.md`（含贡献者名单）；316 个内部链接/锚点 0 断链。
- 本仓库改动：`AGENTS.md` §1/§3/§4/§7.1/§7.2/§7.3/§9 改为指向新项目（§7.3 重写为「协议事实库」）；根 `README.md`、`docs/README.md`、`devdocs/README.md`、`IMPLEMENTATION_PLAN.md`、`HANDOFF.md`、`REFERENCE_PROJECTS.md`、`design/03`、`design/04` 同步更新；`PROGRESS.md` 历史流水按 append-only 规则不改写。
- 红线不变：官方 PDF 及转写版权归 Sony，仅本地检索核对，不得重新拷回本仓库或提交公开仓库；协议事实仍只依据 §2.1 允许来源。纯文档变更，代码与测试未动。

### 2026-12-31 · 长连复测：2 分钟掉线定性为手机 ROM 智能选网

- 接上真机后按 §11.6 做首次完整长连复测（全量 `logcat -v threadtime` + 20 s 粒度 `dumpsys` 采样，日志 `C:\Users\edo\AppData\Local\Temp\50ni-longrun-0542.log`）；装机 APK 校验确认 Kotlin 侧 `WifiLock`/哨兵/重抢与 Dart 侧 3.5 s 保活、`0xD296` 读取全部在位。
- 时间线：`05:43:11` specifier 请求 → `05:43:17` 连上相机热点（`DIRECT-auE1:ILCE-7C` @5805 MHz，`192.168.0.7/16`）+ `acquireWifiLock lockMode=4` → `05:43:22` 66 ms 取景轮询 → `05:45:20` 掉线（**123 s**，与既有 124 s 一致）→ 三次重抢均弹系统确认框 → `05:45:58` `join timeout (join_failed)` → 此后 9 次采样恒为家 Wi-Fi `he`，未抢回。
- **定性结论（推翻此前「相机可能随后关热点」的猜测）**：`05:45:20.334` `CMD_START_CONNECT nid=8`（家 Wi-Fi）、`wpa_supplicant ... reason=3 locally_generated=1`、`updateNetworkScore [237 WIFI] → Score(0)`、`isWiFiProSwitchOnGoing=true` → 荣耀 WLAN+ / WiFiPro 智能选网把无互联网热点评分降为 0 后主动切走；掉线后相机热点仍在扫描结果、App 仍显示 `192.168.122.1:15740`，**相机没关 Wi-Fi**，机身「常时连接」不是当前瓶颈。
- 附带证伪：DHCP `leaseDuration=86400`（24 h），**排除** 120 s 租约假设；`WifiLock` / `MulticastLock` / 3.5 s PTP 保活 / 66 ms 取景流量均挡不住 `ConnectivityService` 层选网；每次 `requestNetwork` 都弹 `NetworkRequestDialogActivity`，无人确认时「静默重抢」实际不成立。
- 结论已回填 `G:\git\sony-camera-protocol\docs\09-connection-layer.md`（新增 §3.1 完整时间线与 5 条定论、§7 优先级修正、§8 速查两行）与 `docs\10-hardware-and-verification.md`（§2 基线表新增长连复测行、§7 两项待实测标为已定论）。**代码与测试未动**；下一步应先验证「关闭 WLAN+ / 智能选网」能否消除 123 s 周期，再决定重抢路径是否改为前台通知引导。

### 2026-12-31 · 连接体验详细开发文档 + `devdocs` 文档编号规则

- 用户要求「写一个详细的 devdoc，带数字序号」，并规定「`devdocs` 目录下全部文档日后都需要带数字序号，未带的按时间加上」，明确**不执行代码处理**；本轮仅写文档与规则，代码、测试、构建、装机一律未动。
- 新增 `devdocs/design/05-connection-experience-redesign.md`（约 280 行，13 章 + 3 附录，章节与文件名均带数字序号）：把前几轮定稿的「1–4 修复 + 密码记忆 + 认证失败分流 + 重抢收敛 + 连接界面四轮重设计」方案完整落成开发文档，含现状代码链路与关键符号行号、根因（旧键 `suggestion_password` 孤儿键、三层隐式清除、`join_failed` 判据过宽、700 ms 探测扑空、重抢风暴、残留 endpoint）、累计决策表、分层设计（原生 / 平台 API / Dart 状态机 / UI / 文案）、草图 v3 文字化的收起态与展开态规格、改动文件清单、测试与真机验收清单、风险与 C 待实测项、参考项目检索留痕、真机证据时间线附录。
- 编号规则落到 `devdocs/README.md` 新 §1（两位数字序号前缀、同目录内按首次纳入时间递增、`README.md` 索引例外、章节数字层级序号、按时间补号对照表 `PROGRESS`=00 / `IMPLEMENTATION_PLAN`=01 / `capture-manual`=02 / `HANDOFF`=03），并在 `AGENTS.md` §4 增加编号约定、§1 增加第 7 条「连接体验任务先读该 devdoc」。**本次不重命名现存文件**（会牵动 20+ 处引用），仅落规则与对照表；`design/05` 序号由已迁出的协议资料盘点释放后复用。
- 下一步：待用户确认后立即重命名或按方案开工实施（二者互不阻塞）；实施时按 §11 顺序一次做完并跑 `flutter analyze` + 三包测试 + 构建装机 + 7 条真机验收。

### 2026-12-31 · 连接体验重设计实施（`design/05` 一次做完，决策 D32）

- **实施范围**：按 `devdocs/design/05-connection-experience-redesign.md` §11 的要求「§5.1–§5.6 与 UI 整合互相依赖，一次做完」，本次把原生层 → 平台 API → Dart 状态机 → UI → 文案整条链路一次落地（§7.1–§7.8 共 8 个文件）。
- **原生层**（`camera_platform/android/.../CameraPlatformPlugin.kt`）：动态注册 `SUPPLICANT_STATE_CHANGED_ACTION` 监听 supplicant 认证失败（隐藏 API 以字面量内联；保护性系统广播用 `RECEIVER_EXPORTED`，Android 14 才收得到）；`joinOutcome` 增 `authError` / `attempts` 与 `reason=auth_failed`；`readWifiPassword` 首次读取时把孤儿键 `suggestion_ssid` / `suggestion_password` 迁移到 `wifi_password:<ssid>` 并删除旧键（真机现存 `fUp6t9me` 立即可用）；`clearWifiPassword` 增 `includeLegacy` 双键清除；重抢由固定 1.5 s 改为 1.5→3→6→12→24 s 退避（上限 30 s），达 `MAX_REACQUIRE_ATTEMPTS` 后停止并通过 EventChannel 发 `reacquire_exhausted`；`scheduleReacquire` 与哨兵去重（同一时刻只允许一个 join 在飞）；新请求不再无条件注销上一个网络请求，避免拆掉正在撑着的相机 AP（对应根因 §3.3.5）。
- **平台 API**（`camera_platform/lib/camera_platform.dart`）：`WifiJoinFailure` 增 `authFailed` / `busy`；`CameraNetworkJoinOutcome` 增 `authError` / `attempts`（顶层字段 + detail 串双通道，Dart 侧两处都读）；新增 `clearWifiPasswordIncludingLegacy` 与 `getCurrentWifiSsid`。
- **Dart 状态机**（`app/lib/data/connection_controller.dart`）：`joinWifi` 去掉全部隐式清除、改「输入即保存」，返回结构化 `WifiJoinResult`（含 `authFailed`）；确证认证失败或同 SSID 连续第 2 次失败 → 自动清密码并要求重输；`probeCamera` 改真一键（prepare → discover → scan → 唯一相机热点自动 join → 链路就绪轮询 3×700 ms → discover → 握手），多热点才列出供选，无已存密码时用 `pendingPasswordSsid` 让 UI 弹框；切网 / 回前台清 `endpoints` 与 `selected`；重连前校验当前 SSID 仍是相机热点（读不到则放行）；新增 `selectWifi` / `clearPendingPassword` / `discoverAfterJoin`。
- **UI**（`app/lib/features/connect/connect_page.dart`）：按 §6 重排 —— 默认收起的状态按键条（圆点 + 状态文字 + 展开/收起）、右上角三横线菜单（**仅**「忘记相机密码」，无功能说明 / 无 SnackBar / 无确认弹框）、展开态上列三个圆角矩形（探测相机 / 指定 Wi-Fi / 进入取景，图标 14、无副标题、内边距收窄、radius 16）、热点列表常显（点条目 = 选中并显示「已选」，不直接连接）、底部「显示所有 Wi-Fi」开关、手动 IP 收进折叠项、指定 Wi-Fi 表单默认隐藏且**无独立连接按钮**、底部统一长条「连接」键（路由：表单已填 → 选中热点 → 完整流程）；「进入取景」仅 `connected` 可用；删除「在系统设置登记一次」整条 UI 调用链（`registerWifiWithSystem` 方法保留标未使用）。
- **文案**（`app/lib/l10n/tables.dart`）：新增「忘记相机密码 / 展开 / 收起 / 探测相机 / 已选 / 显示所有 Wi-Fi / 更多 / 密码不正确：请重新输入相机屏幕上的密码」；删除「在系统设置登记一次」及其说明文案与旧失败弹框文案；`一键探测相机` 改名 `探测相机`。
- **接口取舍留痕**：§5.4 要求「`WifiPasswordStore` 接口不变」，故「连旧键一起清」做成**可选能力接口** `LegacyKeyAwareWifiPasswordStore`（`implements WifiPasswordStore`），由 `CameraPlatformWifiPasswordStore` 实现；控制器按类型判断后调用，主接口三个方法语义不变。
- **验证**：`flutter analyze` 全仓无问题（app + camera_platform）；`protocol` 139/139、`protocol_replay` 9/9、`device` 5/5、`camera_platform` 15/15、`app` 63/63 全绿；`flutter build apk --debug` 通过（Kotlin 编译通过，产物 `app/build/app/outputs/flutter-apk/app-debug.apk`）。新增/改写用例覆盖 §8.2 的 7 条（认证失败自动重输、取消/超时不存密码、旧键迁移、双键清除且无提示、唯一热点自动连接与连接键路由、折叠/展开/菜单、残留清理）。
- **装机与界面目视（2026-12-31 12:15）**：`adb install -r` 装到 GIA-AN00（Android 12 / SDK 31，`lastUpdateTime 2026-12-31 12:15:40`），`am start` 后进程存活、logcat 无 FATAL/AndroidRuntime；截屏确认收起态（状态圆点 + 状态文字 + 右侧「展开」，其下操作区整体隐藏）、展开态（上列三个圆角矩形「探测相机 / 指定 Wi-Fi / 进入取景」，其中「进入取景」未连接时置灰；热点列表常显 +「显示所有 Wi-Fi」开关 +「手动连接」折叠项；指定 Wi-Fi 表单默认隐藏；底部统一长条「连接」）与右上角三横线菜单（**仅**「忘记相机密码」一项）均与 §6 规格一致。
- **未做与待用户**：**真机连接链路未验**（AI 不假定能直连真机/相机）——按 `design/05` §9 的 7 条清单由用户执行并回填结论；其中「`SUPPLICANT_STATE_CHANGED_ACTION` 在荣耀 Android 12 + specifier 路径能否收到」仍为 **C 待实测**，收不到即走 §5.4 兜底；系统选网 123 s 切走本轮不解决（`reacquire_exhausted` 只通知不做无效重抢）。

### 2026-12-31 · 荣耀持续自动切网：定位为「接入点优先级 + 自动连接」

- 用户反馈关掉 WLAN+ 后仍持续自动切 Wi-Fi，要求排查设置。只读排查设置界面、`settings` 键与 ROM 服务，并对照 §3.1（05:45 长连复测）结论。
- **用户已关对的**：WLAN+（更多 WLAN 设置里灰色）、网络加速（WLAN 页「已关闭」）、`smart_network_switching=0`、`wifipro_auto_open_state=0`。但 `global/hn_wifipro_enable=true` 且 `WiFi_PRO_WifiProStateMachine` 每秒 `APP_SERVICE_QOE_NOTIFY ... 10244`（本 App uid）评估 QoE，说明关界面开关并未停掉底层服务；`hn_wifipro_enable` 不是该界面开关的对应键。
- **真正生效的两个设置**：①「设置网络连接方法」= **自动连接**（`system/wifi_ap_manual_connect=1`，另有手动连接/总是询问）；②「更多 WLAN 设置 → 接入点优先级设定」里 `DIRECT-auE1:ILCE-7C` = **优先级 1（最低）**、`he` = 2、`ASUS` = 10。系统按优先级自动选网必然切回 `he`，与 05:45 `CMD_START_CONNECT nid=8` 吻合。叠加 `system/wifi_to_pdp=1`。
- **App 侧无错**：`NetworkRequest` 已是 `addTransportType(WIFI)` + `removeCapability(INTERNET)` + `setNetworkSpecifier` + 无 timeout 重载，与 SonyCompanion 一致；WifiLock/哨兵/重抢均在位。参考项目按 §5 步骤 2 检索 5 个项目，未命中系统优先级/连接方法相关经验。
- **已执行可逆修复**：相机热点优先级 1 → **10**（系统 Toast「原优先级=1，新设定=10」，其余顺延）；起 `50ni-priority-test-1237.log` 采集待 ≥5 min 复测。若仍切，再把「设置网络连接方法」改「手动连接」并评估关 `wifi_to_pdp`。
- 结论已回填 `G://git//sony-camera-protocol//docs//09-connection-layer.md`（新增 §3.2、§8 速查行、§7 修正）与 `docs\10-hardware-and-verification.md` §7 新增 A 待复测行。代码与测试未动。

### 2026-12-31 · 路 3 实施：分级恢复与静默登记（D33）

- 用户选定「先做路 3」（接受会切，让恢复不弹框）。按 §5 步骤 2 先检索参考项目并留痕 `design/03` 新节：ALS `MainActivity.java:615–676` 的「一次性系统登记 + `enableNetwork` 静默回连 + `onLost` 不重抢」与 SC `CameraConnectionController.kt:553–604` 的「无超时请求 + `network.socketFactory` 绑定 + `onLost` 停连接」为可借鉴思路；协议事实库与 `sevensee`/`phonekit`/`imedecode` 未命中恢复策略。未引入任何参考项目代码。
- 依据 6.5 h 观察日志的 ROM 选网链证据（`HwAutoConnectManager` → `WifiNetworkSelector: netId=8 SSID="he"` → `connectFromUser=false` → `CMD_START_CONNECT`；`WifiConnectivityMonitor` 每小时评估 handover），确认 App 无法阻止切换，改做恢复阶梯：`scheduleReacquire` 重写为观察窗口 + `runRecoveryStep` 三级（系统已回连→bind+`camera_ready`；已存网络→`tryEnableSavedNetwork`+2 s 观察；最后才 specifier），`RECOVERY_OBSERVE_MS=2s`、`savedNetworkReuseTried`/`registrationOffered`/`suggestionStatus` 状态，`detail` 增 `suggestion=`。
- 连上后 `registerCameraSuggestion()` 用 `WifiManager.addNetworkSuggestions()`（API 29+，不启动 Activity）按 SSID 幂等登记候选；5 次耗尽后一次性 `openWifiAddNetworks` 跳普通 WLAN 设置页并发 `reacquire_exhausted`。Dart 侧 `_onNetworkEvent` 增该分支（状态条一句可执行文案，不弹框、不重抢），`camera_platform.dart` 事件注释同步；新增 1 个控制器用例。
- **验证**：`flutter analyze` 全仓无问题；`app` 66/66、`camera_platform` 15/15、`protocol` 139/139、`protocol_replay` 9/9、`device` 5/5；`flutter build apk --debug` 通过（补 `ANDROID_HOME=C:/Users/edo/android-sdk`，产物 `app/build/app/outputs/flutter-apk/app-debug.apk`，Kotlin 编译通过）。
- **未做与待用户**：不改系统设置键（路 1/2）、不加回「在系统设置登记一次」UI、不额外 `bindSocket`；真机 5 条验收见 `design/05` §14.7 与 B7，AI 不声称真机通过。结论已回填 `G:\git\sony-camera-protocol\docs\09-connection-layer.md` §3.3 与 §8。两侧仓库均未提交。

### 2026-12-31 · 路 3 真机验收（D33 复测）：登记成功，但「不弹框恢复」被 ROM 权限与切网封死

- 装 20:00 构建的新 APK（`lastUpdateTime 2026-12-31 23:21:18`），dex 内核对含 `registerCameraSuggestion` / `tryEnableSavedNetwork` / `reacquire_exhausted` / `RECOVERY_OBSERVE_MS` / `suggestion=`。基线：`he`（Net ID 8）、系统 suggestion 仅 `DI1776D531`、无相机热点 suggestion。起 `50ni-route3-verify-2321.log`（12.1 万行）并 `am start` 拉起 App。
- **首次连接链路成功**：23:24:31 弹 `NetworkRequestDialogActivity`（首次确认，用户点了连接）→ 23:24:33 `prepareForForcedConnection: SSID="DIRECT-auE1:ILCE-7C"` → `23:24:35.082 suggestion registration status=0` + `specifier connected to DIRECT-auE1:ILCE-7C`；系统侧 `WifiService: Upload apk action event: add network suggestion`，`dumpsys wifi` 出现 `Package Name: dev.fiftyni.image / Has user approved: true`。界面「握手成功 / connected / PTP·IP 相机热点模式」，发现相机 `192.168.122.1:15740`。
- **连上只保持 2 分 3 秒**：`23:26:38.403 CMD_START_CONNECT my state L3ConnectedState nid=8` → `wpa_supplicant: CTRL-EVENT-DISCONNECTED bssid=76:**:**:**:cf:81 reason=3 locally_generated=1` → `connectToNetwork he` → `23:26:38.702 CTRL-EVENT-CONNECTED` 到 `he` 的 bssid。与历史 05:45 / 12:29 复测一致，仍是 ROM 主动切网。
- **三级阶梯实测结果**：观察窗口 1.5 s 到期时 `currentWifiSsid()` 仍是 `he`（① 不成立）；`tryEnableSavedNetwork` 的 `wifiManager.configuredNetworks` 被拒 —— `23:26:40.044 WifiService: getConfiguredNetworks not allowed for uid=10244`，后续更明确 `Permission violation ... UID 10244 has no location permission`（② 不成立）；`23:26:40.046 re-acquiring ... via specifier (last resort)`，随后弹 `NetworkRequestDialogActivity`（即用户截图里「要与50ni-image搭配使用的设备」），无人确认 → `23:27:40 join timeout (join_failed)`，`23:28:43`/`23:29:49 (hotspot_missing)`，`23:30:01`/`23:30:26 specifier unavailable`，`23:30:26 re-acquire gave up`。
- **ROM 抢回的硬证据**：`23:26:42.189 AllSingleScanListener: WNS candidate-"DIRECT-auE1:ILCE-7C"` → `connectToNetwork ... Connect to "DIRECT-auE1:ILCE-7C"`，仅 **230 ms** 后 `23:26:42.419 Connect to "he" ... from "DIRECT-auE1:ILCE-7C"`。即 specifier 确实把链路拉回过相机，但 ROM 立刻抢走；App 侧阶梯挡不住这一层。
- **`hotspot_missing` 是误判**：App 进后台后 `23:30:01.973 Permission violation - getScanResults not allowed for uid=10244 ... has no location permission`，扫描被拒而非相机热点消失（用户截图显示热点「信号强」）。
- **耗尽兜底未生效**：`23:30:26.043 START ... WIFI_ADD_NETWORKS ... result: 102` → fallback `WIFI_SETTINGS` 同样 `result: 102`，并带 `Background activity start [callingPackage: dev.fiftyni.image ... procState: CACHED_ACTIVITY]`；用户当时切到微信，后台启动 Activity 被系统限制，设置页未打开。
- **UI 状态未同步（既有缺陷，非路 3 引入）**：`startNetworkWatcher.onLost` 用 `cm.getNetworkCapabilities(network)` 判 `TRANSPORT_WIFI`，网络已丢失时返回 null，`lost` 事件不发，Dart `_onNetworkEvent` 的 `lost` 分支不被触发，所以手机已在 `he` 而 App 仍显示「握手成功 / connected」。
- **存疑待查**：`dumpsys wifi` 中 `dev.fiftyni.image` 名下唯一 suggestion 的 `SSID=DI1776D531`（另有 `WifiNetworkFactory` 的 specifier 也带 `SSID=DI1776D531`），而日志明确 `status=0 for DIRECT-auE1:ILCE-7C`；荣耀 ROM 是否改写/替换了 suggestion 的 SSID 未定论，不能算「相机热点已登记成功」。
- **结论**：路 3 的「静默登记 + 耗尽跳设置页」机制有代码与系统侧证据，但**核心目标（切走后不弹框恢复）在这台荣耀上未达成**：①② 被 ROM 权限封死、③ 必然弹框且 ROM 230 ms 抢回。下一步应回到**路 1（让 ROM 没得选：`he` 不自动连接 / 手动连接）**做一次针对性复测，或修上述 App 侧三处缺陷（watcher 的 `lost`、后台跳转、`hotspot_missing` 误判）。代码、测试、两侧仓库本轮均未改动/提交。

### 2026-12-31 · 三横线菜单加 FAQ 与连接稳定性教程（D34）

- 用户在路 3 真机复测结论后另指派：不改系统设置、不继续改恢复逻辑，改为「三横线菜单加 FAQ 子菜单 + 把解决方法写成教程」。按 §5 步骤 2 先检索 6 处参考项目/协议事实库，留痕 `design/03` 新节：**无 App 内 FAQ 页实现经验**，仅 `sevensee` 的 `INSTALL_GUIDE.md` 图文引导可作分步形式参考，未引入其代码/文案/图片。
- **形态约束**：`connect_page.dart:243` 的 `PopupMenuButton<String>` 不接受嵌套二级菜单，故落为菜单第二项「常见问题」→ `Navigator.push` 到只读 `FaqPage` → `ExpansionTile` 问题列表 → 展开式分步教程（`SelectableText` 便于复制 SSID/设置项名）。与既有 `import '../liveview/live_view_page.dart'` 的页面导航同构，未引入 features 间业务依赖。
- **教程内容**（`design/06` §4 母本，App 内为同源精简版）：现象 → ROM 智能选网成因与真机证据（`CMD_START_CONNECT nid=8`、`locally_generated=1`、`HwAutoConnectManager → WifiNetworkSelector → connectFromUser=false`、230 ms 抢回、热点仍在扫描结果、租约 86400 s）→ 5 步操作：① 家里 Wi-Fi 取消保存/关自动连接（机制推断最有效，**待实测**）；② 关网络加速/WLAN+（**已实测单独不够**）；③ 接入点优先级调高（**效果空白**，因 1→10 那轮复测没连过相机）；④ 设置网络连接方法改手动连接（**未实测**且有全机副作用）；⑤ 飞行模式砍 Wi-Fi→蜂窝（对 Wi-Fi→Wi-Fi 无用）→ 已知做不到的事、5 步验证法、进阶 adb 只读核对键。专门加一条解释「要与50ni-image搭配使用的设备」是系统 `NetworkRequestDialogActivity` 而非 App 弹框。
- **改动**：新增 `design/06-faq-and-wifi-stability-guide.md`（带序号 + 数字层级章节）、`app/lib/features/faq/faq_page.dart`；`connect_page.dart` 菜单加项并把 `_onMenuSelected` 改为 if 分发；`l10n/tables.dart` 增 11 条短标签英文映射（长正文暂仅中文，记为 §6.3 待办）；`widget_test.dart` 菜单断言由 `findsOneWidget` 改 `findsNWidgets(2)` 并新增「点常见问题进 FAQ 页」用例；`design/05` §6.1 菜单规格、`devdocs/README.md` 索引同步；`design/03` 追加检索留痕；§4 加 D34、§3 加 B8。
- **验证**：`flutter analyze`（app + camera_platform）无问题；`app` 67/67、`camera_platform` 15/15、`protocol` 139/139、`protocol_replay` 9/9、`device` 5/5 全绿。真机 4 条验收见 `design/06` §6.2（B8），**AI 不声称真机通过**。
- **未做**：不改系统设置键、不动路 3 的 Kotlin/Dart 恢复逻辑、不写英文长正文、不还原优先级 1→10 的可逆调整（待按教程第 3 步复测后再定）。两侧仓库均未提交。

### 2026-12-31 · 菜单定稿三项与设置页（D35）

- 用户确认 FAQ 保持「一页 + 答案折叠、点击打开」（上一轮已实现，本轮补 `findsNothing` + `find.byType(ExpansionTile), findsNWidgets(2)` 断言固定），并追加「设置」「主页」两个入口、把「忘记相机密码」移入设置页、设置页加「主题设置」，主页入口正式命名为「主页」。
- **形态**：菜单三项 `faq` / `settings` / `home`；`_onMenuSelected` 三分支（push `FaqPage` / push `SettingsPage(onForgetPassword: _forgetCameraPassword)` / `popUntil(route.isFirst)`）。设置页两个 `ListTile`：忘记密码（回调注入、静默无提示，保持 `design/05` §5.5）、主题设置（`ValueListenableBuilder` 显示当前配色名）。
- **主题选择器取舍**：按 §5 步骤 2 检索，phonekit 有 `pickTheme()` / `ThemeController` / `AppTheme.presets`（6 配色）。直接调用 `pickTheme` 时其 `_ThemeDots` 把 63px 圆点塞进 58px `SizedBox`，widget test 抛 6 个 RenderFlex 溢出异常（真机 debug 也会有溢出提示）。**不修改 UI 基座**，改为复用 `AppTheme.presets` + `ThemeController.apply()`、自绘无圆点 `showModalBottomSheet`（`_showThemePicker`）；缺陷与绕开记入 `design/06` §3.4 / §6.3 与 `design/03` 新节留痕。
- **测试调整**：原「菜单只忘记密码」用例改为「设置页忘记密码」；新增主题选择器用例（打开 6 配色、点「酒红正式」后 `themeId` 变 `gov`，`addTearDown` 还原 `blue`）、主页入口无操作用例；FAQ 用例加默认折叠断言；菜单断言 `findsNWidgets(3)` 且「忘记相机密码」在菜单中 `findsNothing`。
- **验证**：`flutter analyze`（app + camera_platform）无问题；`app` 69/69、`camera_platform` 15/15、`protocol` 139/139、`protocol_replay` 9/9、`device` 5/5 全绿；`git diff --check` 仅既有 CRLF 警告。真机 5 条验收见 `design/06` §6.2（B8），**AI 不声称真机通过**。
- **文档**：`design/06` §3（结构规格重写、新增 §3.4）、§5 改动清单、§6 验收与风险；`design/05` §6.1；`devdocs/README.md` 索引；`design/03` 追加留痕；§4 加 D35、§3 更新 B8。教程母本 §4 内容未变。
- **未做**：不改系统设置键、不动路 3 恢复逻辑、不改 phonekit、不还原优先级 1→10 的可逆调整；两侧仓库均未提交。

### 2026-12-31 · 菜单顺序调整与装机（D36）

- 用户要求把三项顺序倒过来：**主页 → 设置 → 常见问题**。`connect_page.dart:249` 的 `itemBuilder` 顺序改为 `home / settings / faq`；`_onMenuSelected` 的 `faq`/`settings`/`home` 三分支不动，避免牵连导航逻辑。
- **测试**：`widget_test.dart` 菜单用例新增顺序断言，收集 `tester.widgetList<PopupMenuItem<String>>` 的 `value` 并断言 `['home','settings','faq']`，把顺序固定住。
- **验证**：`flutter analyze` 无问题；app 69/69 全绿（camera_platform 15、protocol 139、replay 9、device 5 本轮未重复跑，代码未触及）；`flutter build apk --debug` 通过；23:56:46 `adb install -r` 装机成功（GIA_AN00），monkey 启动无崩溃。
- **真机确认**：`uiautomator dump` 得三项 bounds 自上而下为 `主页 [720,132][1056,276]` / `设置 [720,276][1056,420]` / `常见问题 [720,420][1056,564]`；截图 `50ni_menu_order.png` 目视一致。**B8 第 1 条（菜单三项及顺序）视为已验**，其余 4 条仍等用户。
- **文档**：`design/06` §3.2.1/§3.3/§5.3/§6.2、`design/05` §6.1、`devdocs/README.md` 索引同步为 D36 顺序；§4 加 D36、§3 更新 B8、`design/03` 追加检索留痕。教程母本 §4 内容未变。
- **未做**：不动系统设置键、不动路 3 恢复逻辑、不还原优先级 1→10 的可逆调整；两侧仓库均未提交。

### 2027-01-01 · 真机「点两次才能发现相机 / 连不上」的定位与修复（D37）

- **背景**：用户 12-31 12:21 反馈「1 需要点两次才能发现相机 2 连不上，看手机截屏和日志」。本轮先取证（截图 + `dumpsys wifi` + `logcat` + `cmd wifi list-scan-results`）再改代码。期间另一 AI 已把路 3 分级恢复、FAQ 页、设置页、菜单顺序合入工作区（D33–D36，APK 23:56 已装机），本轮在其之上继续，**没有回退或覆盖对方的改动**。
- **取证结论（三条）**：
  1. **`DI1776D531` 与相机热点无关**：它是框架给本 App 的网络请求起的内部 configKey（`configKey=DI1776D531 uid=10244 name=dev.fiftyni.image`、`addOrUpdateNetworkInternal` 同一 key 反复出现）。相机的真实 SSID 仍由 `mUserApprovedAccessPointMap {dev.fiftyni.image=[AccessPoint: DIRECT-auE1:ILCE-7C, 76:7a:90:0c:cf:81, 2]}` 与 `NETWORK_CONNECTION_EVENT … "DIRECT-auE1:ILCE-7C"WPA_PSK` 两处互证。**D33 验收里的「存疑」到此更正**：不是 SSID 不匹配，不用改 SSID。
  2. **系统扫描缓存会过期十分钟**：`cmd wifi list-scan-results` 的条目 `Age(sec)=613`，而 `startScan()` 在被限流时原样返回这份缓存；旧实现「固定等 1.5 s 再读一次」会把「相机就在附近」报成「没有热点」——这正是「点两次才能发现相机」的机制。
  3. **此刻相机热点没在广播**：2027-01-01 00:0x 强制 `cmd wifi start-scan` 后扫描结果为空，BSSID `76:7a:90:0c:cf:81` 缺席；此前 12:29:36 与 23:26:42 两次 `ASSOCIATION_REJECTION statusCode: 16` 也是相机侧拒绝关联。**当前连不上属物理环境，不是代码路径缺失**。
- **改动**：
  - 原生 `CameraPlatformPlugin.kt`：`scanWifiNetworks` 由「固定等 1.5 s 读一次」改为**轮询**（`SCAN_POLL_INTERVAL_MS=400` × `SCAN_POLL_MAX_ATTEMPTS=15`，结果集与扫描前快照不同即提前返回）；`collectScanResults` 每个条目附带 `bssid`；`onAvailable` 成功后 `rememberCameraBssid()` 记住相机 BSSID（相机改名 `DIRECT-<随机>` 也能认出）；新增 `listRememberedSsids` / `cameraBssid` 两个只读通道。
  - 平台层 `camera_platform.dart`：`WifiNetworkInfo` 增 `bssid`（默认空）；新增 `listRememberedSsids()` / `cameraBssid()`。
  - 桥接 `network_bridge.dart`：新增 `listRememberedSsids()` / `cameraBssid()`。
  - Dart `connection_controller.dart`：`probeCamera` 在扫描为空时用**已记住的相机 SSID** 直接发起连接（不再要求先扫到热点）；`scanWifi` 除索尼命名规律外，额外接受「BSSID 等于上次连过的相机」的热点。
  - UI `connect_page.dart`：两处密码框 `autocorrect: false` + `enableSuggestions: false`，并加「显示/隐藏密码」开关，让用户能逐字核对大小写（真机出现过 `fUp6t9me` 存成 `fUp6T9me`）；`l10n/tables.dart` 增 2 条英文。
- **验证**：`flutter analyze`（app + camera_platform）无问题；app 71/71、camera_platform 16/16、protocol 139/139、protocol_replay 9/9、device 5/5 全绿；`flutter build apk --debug` 通过并 `adb install -r` 装机。**真机复测待用户**（需相机开启热点且停在等待连接界面）。
- **未做**：不改 ROM 选网行为、不加回「在系统设置登记一次」UI、不动系统设置键；不猜相机密码内容（必须以相机屏幕为准）；两侧仓库均未提交。

### 2027-01-01 · 拍摄时延预算与提速（D38）

- **背景**：用户反馈「拍摄照片的速度太慢了」。本轮先把一次拍摄拆成分段预算（§7 的 `design/07` §2），再逐段消掉与「拍到」无关的固定开销。
- **根因**：①**固定 900 ms 半按盲等**——`shooting_controller.dart` 的 `halfPressHold = 900 ms` 与镜头是否合焦无关，`design/03` 的 D31 条目早在三轮前就给出正确做法（按 `0xD213` 合焦门控，官方枚举 + 参考实现三方一致）但代码一直没实施；②拍后诊断属性刷新挡在「已拍摄」之前，还与预览下载抢同一条命令通道；③PostView 探测粒度 200 ms、下载分片 512 KB 各多一次往返；④**UI 要等整条链路跑完才出文案**，把约 1 s 的固定开销全部变成体感等待。
- **改动**：`packages/protocol/lib/src/capture/shooting_controller.dart`（合焦门控：缓存已合焦立即按 S2，否则 220 ms 后每 110 ms 轮询 `0xD213`，上限 600 ms / 4 次探测；拍后诊断刷新后置；新增 `onShutterReleased` 回调；新增分段耗时埋点）；`packages/protocol/lib/src/capture/post_view.dart`（探测间隔 100 ms、下载分片 1 MiB、下载耗时日志）；`app/lib/data/capture_controller.dart`（两阶段反馈：「已拍摄 · 正在取预览…」→ 预览到手再补「已拍摄 · 预览 N KB」；`shooting` 改为构造体内建以便回调到控制器）。
- **验证**：`flutter analyze`（app + camera_platform）无问题；app 72/72、camera_platform 16/16、protocol 142/142（新增 3 个合焦门控用例 + 1 个 App 两阶段反馈用例）、protocol_replay 9/9、device 5/5 全绿；`flutter build apk --debug` 通过并 `adb install -r` 装机（`lastUpdateTime 2027-01-01 00:33:03`），启动无崩溃。
- **待用户实测**：真机按一次快门，抓 `[cap] 拍摄时序：…` 那一行确认合焦门控命中情况与 PostView 下载耗时；「慢」从此有分段数据，不再靠猜。
- **未做**：不改 S1/S2/S1 控制顺序与协议语义；不为「更快」牺牲对焦正确性；不动 D31 的另一条未闭环结论（遥控快门是否真的让机身出片）；两侧仓库均未提交。

### 2027-01-01 · 三横线菜单改底部导航栏（D39）

- **背景**：用户要求「将三横线菜单改为底部按钮，给我个方案看看」。给出两案并用大白话讲清差别：**A = 连接页底部三条按钮**（点进去是新页面，靠返回键回来）、**B = 全 App 底部标签栏**（三个栏目原地切换、底栏常驻）；用户选定 **B**。
- **参考项目检索留痕**（§5 步骤 2，见 `design/03` 新节）：检索 6 处 —— `phonekit` **无**底栏组件（故用 Flutter 内置 `NavigationBar`，不动基座、不加第三方依赖）；`SonyCompanion`（GPL-3.0，只读）`navigation/SonyCompanionRoot.kt` + `RootNavigationChrome.kt` 是「根导航壳 + 壳级 `SnackbarHost` + `navigationBarsPadding()`」的现成做法，**思路可借鉴、代码未抄**；`a7c-lut-studio` 只命中系统导航栏配色；`sevensee` / `a7c_custom_lut` 无命中；`imedecode` 只命中 Material 组件库源码（clean-room 红线，不使用）。
- **改动**：新增 `app/lib/home_shell.dart`（`HomeShell`：全 App 唯一 `Scaffold` + `ThemedAppBar` 标题随栏目变 + `IndexedStack` + Material 3 `NavigationBar` 三目的地「主页 / 设置 / 常见问题」；壳创建并持有 `ConnectionController`、实现「忘记相机密码」回调）；`app/lib/app.dart` 的 `home` 改为 `HomeShell`；`ConnectPage` / `SettingsPage` / `FaqPage` 去掉各自的 `Scaffold` 与标题栏、降级为栏目内容（连接页同时移除三横线菜单、`_onMenuSelected`、`_forgetCameraPassword` 及 faq/settings import）；`widget_test.dart` 4 个菜单用例改走底栏目的地、连接类用例改用 `Scaffold(body: ConnectPage(…))`、新增「底栏三目的地 / 无三横线」断言。`packages/*` 与 `camera_platform` 本轮**一行未改**。
- **关键取舍**：①三个栏目各带 `Scaffold` 会让 `ScaffoldMessenger` 把 snack bar 投给**最后注册**的 `Scaffold`（`IndexedStack` 会同时建出三个），连接页的提示会落进不可见的 FAQ 栏目 → 改为壳内唯一 `Scaffold`；②连接栏目必须常驻（切走再回来不能重跑 `prepare`/`discover`），设置/FAQ 惰性构建；③取景页仍是 push 的独立 route，底栏不出现，拍摄时全屏无干扰。
- **验证**：`flutter analyze`（app + camera_platform）无问题；app **72/72**、camera_platform **16/16**、protocol **142/142**、protocol_replay 9/9、device 5/5 全绿。
- **未做与待用户**：不改协议层/平台层、不改 FAQ 教程正文、不做「再按一次退出」的 `PopScope`；**真机 5 条验收（底栏三项、原地切栏、连接状态不重置、取景全屏）待用户回填**，AI 不声称真机通过。新建设计文档 `devdocs/design/08-bottom-navigation-shell.md`；`design/05` §6.1/§7.6/§8.2.6/§9.5 与 `design/06` §3.1/§3.2/§3.3/§5/§6 按 D39 修订。两侧仓库均未提交。

### 2027-01-01 · 系统确认框被关掉时不再死等 60 秒（D40）

- **背景**：用户反馈「点击探测相机，失败后卡住」。本轮先取证（logcat + uiautomator + 截图）再改代码。
- **取证**：01:05:20.054 系统启动 `com.android.settings/.wifi.NetworkRequestDialogActivity`；01:05:21.673 确认框消失、焦点回 App，**期间无任何 `prepareForForcedConnection` / `ASSOCIATION`**（用户没点确认）；此后 App 停在 `preparing`，状态条写「连接 Wi-Fi…（请在弹出的系统确认框中点「连接」）」、按钮全禁用，直到 01:06:20.105 原生 60 s 截止 `specifier join timeout (join_failed)` 才恢复。**两个缺陷**：①框架在用户关掉确认框时**不回调 `onUnavailable()`**，App 只能空等自己的截止时间；②超时文案让用户去点一个**根本不存在的「连接」按钮**——截图证实弹框在相机没开机时写的是「找不到设备。请确保设备已开启并可连接到网络。」，按钮只有「取消 / 重试」。
- **改动**：`app/lib/data/connection_controller.dart` —— `joinWifi` 用 `Future.any` 让平台调用与「取消信号」赛跑，信号由 `onAppResumed()` 触发（确认框属于 Settings 应用，关掉它我们就回前台）；新增可注入的 `joinCancelGrace`（默认 6 s）后复查手机是否已在相机热点上，避免误杀「用户已确认、正在关联」的正常连接；取消**不算失败**：不清密码、不弹重输框、不计失败次数；`WifiJoinResult` 增 `cancelled` 标记；等待中与失败文案补「提示找不到设备时请先让相机开机」。`camera_platform/.../CameraPlatformPlugin.kt` —— 截止时间到且热点一直看得见时单独报 `timeout`（不再混用 `join_failed`），让 Dart 能区分「连不上」与「没确认」。`app/test/connection_controller_test.dart` —— 假桥接支持「永不返回的 join」，新增 2 个用例（关框即收场 / 已确认则继续等）。
- **验证**：`flutter analyze`（app + camera_platform）无问题；app **74/74**、camera_platform 16/16 全绿（protocol 142 / replay 9 / device 5 本轮未重跑，代码未触及）。**真机已验证**（AI 抓 logcat + 截图）：01:17:25.851 确认框弹出 → 点「取消」→ 状态条立刻变为「已关闭系统确认框，未开始连接相机热点：请重新点「连接」」，阶段回到 `idle`，按钮恢复可点（修复前需等满 60 s）。
- **未做与待用户**：不做「确认框还在时主动取消」的按钮、不缩短 60 s 截止时间（它只在确认框被无视时兜底）、不改 ROM 行为；**相机的连接成功路径仍待用户实测**（本轮相机热点已不在广播，扫描结果里没有 `DIRECT-…:ILCE-7C`）。两侧仓库均未提交。

### 2027-01-01 · 拍照出错的详细计划与执行（D41）

- **详细计划**：`devdocs/design/09-capture-failure-diagnosis-and-fix.md`（取证、两层成因、参考项目留痕、5 步改动、离线验证矩阵、待用户真机清单）；同步 `devdocs/README.md` 索引与 `design/03` 检索留痕。
- **取证**：`adb` 只读确认手机已连 `DIRECT-auE1:ILCE-7C`（5180MHz / 5GHz）、`ping 192.168.122.1` 通、当时无 15740 活跃连接、装机包为 01:56:36 的未提交版本；荣耀 ROM 吞 `I/flutter`，logcat 无 `[cap]` 行；取景页错误文案限 3 行导致状态值被截断。**因此本次现场不能定因到单个状态位，修的是确定性缺陷 + 可观测性**。
- **参考项目检索留痕**（§5 步骤 2）：协议事实库 `06-controls-and-shooting.md` §4.3/§5、`02-handshake-and-session.md` §4.1（A 级），`imedecode/docs/PTP_IP_PROTOCOL.md:307,331`（B 级），`SonyCompanion` `SonyRemoteSession.kt:84`（C 级，仅借命令通道排他思路，未抄代码）；`a7c-lut-studio` / `a7c_custom_lut` 无新命中。详见 `design/09` §2 与 `design/03`。
- **改动**：① `live_view_controller.dart`：`pause(exclusive: true)` 抑制 3.5s 保活与 `0xC203` 事件刷新，`resume()` 补一次刷新；`kDefaultSocketSessionMode = SessionMode.ptp` 回到 A7C 2.03 实测 `OpenSession(1)` 基线；`addLog` 接收 `[cap]`。② `shooting_controller.dart`：新增 `onShotConfirmed`；首探 `changesOnly: false`；`0xD215` bit15 与 `0xD249` 任一命中即确认出片；机身有阻塞态（`0xD295`/`0xD21D`/`0xD264`/`0xD21A`/张数 0）或 `0xD215` 已就绪时不补发 `RequestOneShooting(0xD2C7)`。③ `capture_controller.dart`：三阶段反馈（快门已发出 → 确认出片 → 已拍摄），错误文案状态值前置，环形缓冲 `captureLogs`（40 行）与 `onCaptureLog`。④ `live_view_page.dart`：`onCaptureLog` 接线，失败时在错误下方显示最后一行 `[cap]` 诊断。
- **验证**：`dart analyze`/`dart test`（protocol **149/149**，新增 2 个 `0xD215`/阻塞态门控用例与首探全表断言）；`flutter analyze` 全仓无问题；`flutter test`（app **80/80** 新增 3 个用例、camera_platform 16/16、replay 9/9、device 5/5）、Python 工具 23/23 全绿；`flutter build apk --debug` 通过并 `adb install -r` 到 GIA_AN00（`lastUpdateTime 2027-01-01 02:18:34`）。未声称真机拍照通过。
- **待用户实机回填**：`design/09` §7 五条（完整红色错误文字、相机 LCD / 快门声 / 回放新片、`0xD249` 与 `0xD215`、三阶段文案过渡、连拍两张）；据此再决定是否需要针对某个具体机身状态继续修。两侧仓库均未提交。

### 2027-01-01 · 相机连接设置页、50ni 顶栏与连接状态灯（D42）
- **计划与拍板**：先写详细计划 `devdocs/design/10-home-shell-and-connection-indicator.md`（同步 `devdocs/README.md`）；用户拍板 **方案 A**（底栏 4 项，主页日后用于图片浏览），并澄清 **相机名称是日后手机端手工输入的用户备注名，与相机 `DeviceInfo.model` 无关**。
- **参考项目检索留痕**（§5 步骤 2）：`phonekit` `ThemedAppBar` 仅支持 `title/centerTitle/titleSpacing/actions`、无 `leading`/自定义标题，故壳级自绘顶栏并复用 `context.palette`（不改基座，守 §2.2 红线）；`SonyCompanion` 未命中顶栏状态灯换 Wi-Fi 现成组件，仅借 D39 已留痕的「壳级共享 chrome」思路；本仓库 D37/D39/D40 直接复用，未抄 GPL 源码。
- **改动**：`app/lib/home_shell.dart` 顶栏左上 `50ni` + 紧邻 `ConnectionStatusChip`（`AnimatedBuilder` 监听 `_controller`）、底栏 4 目的地（`home / camera_alt / settings / help`）、原 `ConnectPage` 搬入「相机」页、主页轻量概览并预留图片浏览区；新增 `app/lib/features/connect/connection_status_chip.dart`（红/绿灯 + 单行省略号标签 + 预留 `onSettingsTap`）；`ConnectionController` 新增 `cameraDisplayName`（V1 null）、`isCameraConnected`（仅认 `ConnectionPhase.connected`）、`connectionLabel`、`reconnectLastCamera()`（直连记住的相机 SSID、跳过 SSDP/扫描、沿用 D37/D40 关框快速失败）；`widget_test.dart` D39 断言改 4 目的地并新增 2 个 D42 用例，`connection_controller_test.dart` 新增 3 个用例；`l10n/tables.dart` 补 10 条英文映射。
- **验证**：`flutter analyze`（app）无问题；`flutter test`（app **85/85**）全绿；`flutter build apk --debug` 通过，`adb install -r` 装机 GIA_AN00（`lastUpdateTime 2027-01-01 02:53:27`），`monkey` 启动 `pidof=4699`，logcat 无 `FATAL EXCEPTION`。未声称真机 UI/换 Wi-Fi 验收通过。
- **待用户真机回填**：`design/10` §7 五条（50ni 左上与红灯「未连接」、4 栏与相机页内容、连上后绿灯与 SSID、点状态灯一次换 Wi-Fi、切栏不重置与长名称不溢出）；Android 12+ 系统确认框无法静默跳过。两侧仓库均未提交。

## 8. 本文件的更新约定

- 每次任务完成：改 §1 对应里程碑「状态/完成度/证据」，在 §7 末尾追加一条（`### YYYY-MM-DD · 标题` + 结论/证据/下一步）。
- 每发现或解除阻塞：改 §3；决策：追加 §4（编号续 D11…）；风险新进展：改 §5。
- 里程碑完成：状态改「完成」前必须有**证据链接**（提交/PR/tag/实测回填），否则只能写「待验收」。
- 每次协作会话收尾（AI 或人）：确认 §1–§3 与事实一致，再补 §7 一条总结。
