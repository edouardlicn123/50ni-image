# HANDOFF —— 交接文档（2026-12-31）

> 面向下一位接手者（人或 AI）。先读 `AGENTS.md` 与 `devdocs/PROGRESS.md`，再读本文。
> 本文描述**截至 2026-12-31 的现场**（含 M2/M3 真机进展、M4 协议层 + App 层实现、两次 M4 真机实测与 D31 定位、最新 debug APK 已装机；早期实验代码清理记录保留在 §2）；进度真相源仍是 `devdocs/PROGRESS.md`。

## 0. 一句话现状

- **「点探测相机卡住」已定位并修复（2027-01-01，决策 D40）**：用户反馈点「探测相机」失败后卡住。取证发现系统确认框（`com.android.settings/.wifi.NetworkRequestDialogActivity`）被关掉后，**框架不回调 `onUnavailable()`**，App 空等满 60 s（界面全灰、按钮禁用），且超时文案让用户去点一个**根本不存在的「连接」按钮**（弹框在相机没开机时写「找不到设备」+「取消/重试」）。修复：Dart 让连接调用与「取消信号」赛跑（回前台 = 确认框被关，6 s 后复查是否已在相机热点），取消**不算失败**（不清密码）；原生把「截止时间到且热点可见」单独报 `timeout`；文案改成说人话。离线全绿（app 74 / plugin 16），**真机已验证**：关框后立刻回到可操作状态。详见 `design/05` §16。
- **三横线菜单已改成底部导航栏（2027-01-01，决策 D39）**：用户要求把连接页右上角的三横线菜单改成底部按钮，在「底部三按钮条」与「真·底部标签栏」两案中选定后者。新增 `app/lib/home_shell.dart`：`HomeShell` 持有全 App **唯一** 的 `Scaffold`，标题栏标题随栏目变（`连接相机` / `设置` / `常见问题`），底部是 Material 3 `NavigationBar` 三目的地「主页 / 设置 / 常见问题」；`ConnectPage` / `SettingsPage` / `FaqPage` 去掉各自的 `Scaffold` 与标题栏、降级为栏目内容，三横线菜单与 `_onMenuSelected` 整体移除。连接栏目常驻（切走再回来不重跑探测），设置/FAQ 惰性构建，取景页仍是全屏 route（底栏不出现）。离线全绿（app 72 / protocol 142 / plugin 16 / replay 9 / device 5），**真机 5 条验收待用户回填**（见 `design/08` §4.2）。
- **拍摄提速已实施（2027-01-01，决策 D38）**：用户反馈「拍摄照片的速度太慢了」。把一次拍摄拆成分段预算后，消掉三处与「拍到」无关的固定开销：固定 **900 ms 半按盲等**改为 **`0xD213` 合焦门控**（`design/03` D31 条目早有结论但代码未实施；缓存已合焦立即按 S2，否则 220 ms 后每 110 ms 轮询，上限 600 ms / 4 次探测，**只会更快不会更慢**）；拍后诊断属性刷新**后置**到预览之后；PostView 探测 200→100 ms、下载分片 512 KB→1 MiB；并加**两阶段反馈**（快门释放即显示「已拍摄 · 正在取预览…」，预览到手再补「已拍摄 · 预览 N KB」）。新增分段耗时埋点 `[cap] 拍摄时序：合计 N ms（基线快照…、合焦门控…、PostView获取…）`，下次真机复测用 `adb logcat | findstr "[cap]"` 就能知道慢在哪一段。离线全绿（app 72 / protocol 142 / camera_platform 16 / replay 9 / device 5），新 APK 已装机（00:33:03）。详见 `design/07`。
- **真机两个问题已定位并修复（2027-01-01，决策 D37）**：用户反馈「①需要点两次才能发现相机 ②连不上」。取证结论：`DI1776D531` 是框架给本 App 网络请求的**内部 configKey**（相机热点真实 SSID 仍是 `DIRECT-auE1:ILCE-7C`，**不用改 SSID**）；系统扫描缓存会过期十分钟（`Age(sec)=613`）而旧实现只读一次 → 原生扫描改为轮询式；`probeCamera` 在扫描为空时改用**已记住的相机 SSID** 直接发起连接，**第一次点按就应当连上**；密码框关闭输入法自动更正并加「显示密码」开关（真机出现过 `fUp6t9me` 被存成 `fUp6T9me`）。离线全绿（app 71 / plugin 16 / protocol 139 / replay 9 / device 5），新 APK 已装机，**真机复测待用户**（需相机热点开启）。详见 `design/05` §15。
- **连接体验重设计已实施（2026-12-31，决策 D32，待真机验收）**：按 `devdocs/design/05-connection-experience-redesign.md` 一次做完原生层 → 平台 API → Dart 状态机 → UI → 文案：真一键探测（唯一相机热点自动加入并握手）、密码记忆修复（输入即保存、`suggestion_*` 旧键迁移、确证密码错自动要求重输、菜单「忘记相机密码」双键清除）、重抢退避 1.5→3→6→12→24 s 并在达上限后发 `reacquire_exhausted`、切网/回前台清残留地址、界面改为「默认收起的状态条 + 右上角三横线菜单 + 展开后上列三圆角矩形 + 常显热点列表 + 底部统一长条连接键」，并删除「在系统设置登记一次」整条调用链。离线全绿（`protocol` 139 / `replay` 9 / `device` 5 / `app` 63 / `camera_platform` 15），`flutter analyze` 无问题，`flutter build apk --debug` 通过并已于 2026-12-31 12:15 `adb install -r` 装机（GIA-AN00，启动无崩溃，界面三项已目视确认）；**连接链路真机未验**。**真机 7 条验收见 `design/05` §9**：点「连接」一次成功 / 故意输错密码自动重输 / 不点系统确认框等超时后密码仍在 / 重启 App 密码仍在 / 菜单「忘记相机密码」生效且无提示 / 5 分钟内确认框不反复弹 / 启动默认收起。其中「supplicant 认证失败广播在荣耀 Android 12 能否收到」为 C 待实测，收不到则自动走「同 SSID 连续第 2 次失败按密码错处理」兜底。

- **已提交并验证**：M1（协议核心 M1-1～M1-6）全部完成，在真机 A7C（固件 2.03）上跑通「持久 GUID 握手 → `GetDeviceInfo` → `0x9209 [0]` 属性表 97 项 → `0xC203` 事件」（M1 收尾时为 `56842a9`，协议包当时 87 单测；当前最新见 §7 最新条，protocol 133 / 全仓库 Dart 193（protocol 133 / replay 9 / device 5 / app 39 / camera_platform 7）+ Python 23 全绿）。
- **原未提交实验代码已清理提交**：B2 ②卡内枚举 / ③删除 / ④录像键 与 `0x9209 [1]` 增量布局所用的会话 API、`PtpObjectInfo`、`CameraDiagnostics` 已补单测、同步 `FakeCamera` 并提交；`connect_page.dart` 已去掉临时的 `runExperiments: true`（默认 false，常规连接不触发实验/删除）；全仓库回归通过（Dart 125 + Python 23）。**实验结论本身仍未闭环**（见下条与 §3）。
- **M2 真机验收 1/3 通过（2026-12-29 下午）**：启动闪退已修复并提交 `b6d8ba8`；App 显示「握手成功 · 当前阶段：connected」，探测日志完整走通握手；手机连原厂热点 `DIRECT-auE1:ILCE-7C` 实测 **5GHz / 5825MHz**，属性表本次 **96 项（可写 30，3105B）**（M1 收尾那次为 97 项/3626B，属性集随相机状态浮动，客户端以 8B 头 `recordCount` 为准）。验收 ②（断 Wi‑Fi 重连）、③（权限拒绝降级）仍待用户；本机 Android 12/SDK 31，`NEARBY_WIFI_DEVICES` 权限项不适用。
- **参考项目代码地图**：只读检查四个浅克隆项目（633 文件），产出 `devdocs/design/04-reference-code-map.md`（逐文件行号级定位与上游矛盾登记）。
- **M3 真机已见取景画面（2026-12-29 16:00，相机已没电）**：重连相机后「进入取景」能显示实时画面；此前「一直等待取景帧」为轮询失败被 UI 吞掉，已由 `5be2ec7` 补错误上浮与诊断日志（首错未留存）。帧率 ≥10fps、切模式 UI 跟随、回前台不黑屏三项待充电后逐项验收。
- **M3 取景与状态实现完成（离线全绿，2026-12-29 晚）**：协议层新增 `GetObject(0x1009)` + `0xFFFFC002` 三档 JPEG 解析（零拷贝）+ `LiveViewPoller`（33ms、队列长度 1、错误预算、可取消定时器）+ `CameraStatus`；App 新增 `LiveViewController`/`LiveViewPage`（黑底取景 + 8 项状态栏 + 生命周期暂停恢复 + 重新连接）与连接页「进入取景」入口；protocol 117、app 22 全绿；真机三项验收（≥10fps / 模式切换跟随 / 回前台不黑屏）待用户，未实测。
- **M4 真机实测未通过（2026-12-30，D31，当前最重要）**：两次真机按快门都拿到 `S2 响应 0x2001`，但相机**没有实际拍照**——第二次（16:41）用户确认：无快门声、无新照片、相机无错误提示，相机自身屏幕一直显示实时取景、期间未关机。同时 `0xD215` 始终 `0x0000`、`GetObjectInfo(0xFFFFC001)` 始终 OK+空数据（无待取预览）；取景 `GetObject(0xFFFFC002)` 自 16:41:14 起持续 `AccessDenied (0x200f)`（**按快门前已开始**，手机画面是冻结旧帧）。→ 当前首要问题不是 PostView，而是**遥控快门没生效**（与 2026-12-29 录像键“命令 OK 但无动作”同一症状）；离线测试全绿但真机未通过，详见 §3.9。
- **最新 debug APK 已安装到手机（2026-12-30 16:01）**：在 `a8726c6` 基础上加入「检测相机 Wi-Fi」（扫描并按 `DIRECT-xxxx:ILCE-7C` 规律匹配索尼热点，D29），已 `adb install -r` 到 GIA-AN00（`lastUpdateTime 2026-12-30 16:01:32`，新权限 `ACCESS_FINE_LOCATION` 待用户首次点按钮时授权）；`main` 与 `origin/main` 一致（已 push）。**等待用户真机验证**：Wi-Fi 检测 + M3 余项 + M4。
- **M4 拍摄与录像实现完成（协议层 2026-12-29 + App 层 2026-12-30，离线全绿，真机未验）**：`packages/protocol/lib/src/capture/` 新增快门/录像/参数/PostView 控制器、`CaptureSession` 窄接口与属性写校验；App 新增 `CaptureController`、参数面板 `PropertyPanel`，取景页加参数/录像/快门按钮与 PostView 预览弹窗；全仓库离线回归全绿（protocol 133 / replay 9 / device 5 / app 33 / plugin 6 / Python 23）；真机未验。
- **真机结论（实验性质，待复核）**：`0x9209 [1]` 确认带同样的 8 字节头；`SDIO_SetContentsTransferMode(2,1,0)` 被接受且 `0xD295` 变 1、触发 `0xC203`；但同一会话里 `GetStorageIDs`/`GetObjectHandles`/`GetNumObjects` 仍返回 `0x2013 StoreNotAvailable`，`DeleteObject(0xFFFFFFFF)` 探测超时 `0x2017`，`MovieRecButton` 按下/抬起均 `0x2001 OK` 但 `MovieRecordingState` 保持 0、无新事件。B2 ②③④ 尚未拿到可用结论。

## 1. 已提交成果（可放心依赖）

| 范围 | 内容 | 证据 |
|---|---|---|
| M0 底座 | `LICENSE`/`NOTICE`、Flutter 工程骨架（`app/` + `packages/protocol`、`protocol_replay`、`device`、`camera_platform`）、协议规格 8 篇（**已迁出至 `G:\git\sony-camera-protocol`**）、`tools/`（`pcap2fixture.py`/`redact.py`/`synth_capture.py` 等 23 单测）、回放引擎 `protocol_replay`（9 单测） | 提交 `0ca8de7`、`9fbcf89`、`e848d81`、`e098a1b` 等 |
| M1-1～M1-4 | 帧/包编解码、`SocketTransport`、`FrameChannel`、`TransactionEngine`（串行、DataIn/Out、幂等重试、tid 校验）、`EventChannel`、`Handshake`、`CameraSession` 状态机（`ptp`/`remoteControl`/`contentsTransfer` 三路径）、`DeviceInfo` 303B 解码 | `protocol` 87 单测；真机日志见 `PROGRESS.md` §7 |
| M1-5 | `DevicePropCode` 139 行属性表、`property_codec.dart`（`0x9209` 数据集 + `0x9205` 值）、`DevicePropertySet`、`A7cProfile`/`CameraCapabilities` | 真机 `0x9209 [0]` 3626B / 97 项（参考表命中 81 + 表外 16；`GetSet=1` 48、启用可写 31）；golden `packages/protocol/test/fixtures/a7c_2.03_properties.bin`（LiveView URL 查询串脱敏） |
| M1-6 | `GuidStore`（Android 走 `camera_platform` 的 SharedPreferences `fifty_ni_image` / `initiator_guid`）、`Pairing`/`PairingGuidance`、连接页掩码 GUID 与配对引导 | 真机重启复用同一 GUID `9394…e776` 直接完成握手 |
| 关键实测事实 | 本机 2.03 **免配对**（随机/持久 GUID 直接 `InitCommandAck`）；`0x9209` 数据带 8B 头（`u32 recordCount + u32 reserved`）；`GetDeviceInfo.devicePropertiesSupported=0`，属性全走 SDIO 扩展；主动事件 tid=`0xFFFFFFFF` | `G:\git\sony-camera-protocol\docs\`（对应 01/02/04/05/06 主题）、`docs/A7C_CAPABILITY.md`、`PROGRESS.md` D16–D20 |

里程碑状态：**M1 完成**；M0 进行中（M0-1 ① 通过、②③④ 未闭环，M0-3 工具完成待实测 fixture，B2/B3 余项等用户）；**M2 实现完成**（真机验收 1/3）；**M3 实现完成**（真机已见取景画面，帧率/模式跟随/回前台待验）；**M4 实现完成**（App 层已接入，离线全绿，真机未验）；M5～M7 未开始。

## 2. 原未提交改动（已清理并按下列方式处理，历史记录）

`git status --short`（基线 `56842a9`）：

```
 M app/lib/features/connect/connect_page.dart
 M packages/protocol/lib/protocol.dart
 M packages/protocol/lib/src/packet/packets.dart
 M packages/protocol/lib/src/session/camera_session.dart
 M packages/protocol/lib/src/session/probe.dart
?? packages/protocol/lib/src/packet/object_info.dart
?? packages/protocol/lib/src/session/diagnostics.dart
```

| 文件 | 改了什么 | 状态 / 风险 |
|---|---|---|
| `packet/packets.dart` | `OperationCode` 补 `getStorageIds(0x1004)/getObjectHandles(0x1007)/getObjectInfo(0x1008)/deleteObject(0x100B)/getPartialObject(0x101B)`；`SdioOperationCode` 补 `sdioSetExtDevicePropValue(0x9205)/sdioControlDevice(0x9207)/sdioSetContentsTransferMode(0x9212)`；新增 `ControlCode`（`s1Button/s2Button/requestOneShooting/movieRecButton=0xD2C8`）与 `ControlValue`（`buttonUp=1/buttonDown=2`）；`responseCodeName` 补 `0x2008/0x2009/0x200A/0x2013/0x2017/0x201D/0xA803` | 纯常量，低风险，无新测试 |
| `packet/object_info.dart`（新） | `PtpObjectInfo` 编解码（`encode()`/`decode()`/`objectFormatName`，支持 0x3001/0x3801/0x3804/0x380B/0xB982 等） | **无单测** |
| `session/camera_session.dart` | 新增 `executeRaw`、`getStorageIds`、`getObjectHandles`、`getObjectInfo`、`deleteObject`、`controlDevice`（LE DataOut，width 1/2/4）、`setContentsTransferMode({mode=1, selectType=1, additionalInfo=0})` | **无单测**；`FakeCamera` 未补这些操作分支 |
| `session/diagnostics.dart`（新） | `CameraDiagnostics`：`runAll()` = 先 `MovieRecButton Up` 释放 → 实验 A（`0x9209 [1]` 初始）→ 实验 C（录像键 Down/Up + 属性/事件采样）；`_contentsTransferBody()`（实验 R：设内容传输模式 → 等 `0xD295=1` → 枚举/删除）目前**未被 `runAll` 调用**，标了 `// ignore: unused_element` | 实验性代码，含删除逻辑（仅删实验开始后 15 分钟内新建对象） |
| `session/probe.dart` | `HandshakeProbe` 增 `runExperiments=false`，握手完成且就绪后如为 true 则 `await CameraDiagnostics(...).runAll()` | 默认关闭，测试不受影响 |
| `protocol.dart` | 导出 `object_info.dart`、`diagnostics.dart` | — |
| `app/lib/features/connect/connect_page.dart` | 探测屏构造 `HandshakeProbe` 时临时写死 `runExperiments: true` | ✅ 已移除（恢复默认 false）；手机上仍是旧实验 APK，需重新构建安装常规包 |

**验证现状（已更新）**：上述未提交代码已清理提交——新增 `object_info_test.dart`（3）、`diagnostics_test.dart`（8）、`camera_session_test.dart` 增 6 个；`protocol` 104 全绿，`protocol_replay` 9、`device` 5、`app` 5、`camera_platform` 2、Python 23 全绿，各包 `analyze` 无问题。证据见 `PROGRESS.md` §7 最新条。

**当前手机上的 APK（已更新）**：2026-12-30 16:01 已安装含 Wi-Fi 检测修复的 debug APK（无 `runExperiments` 自动实验）到 GIA-AN00（`adb install -r` 成功）；此前 15:51 的 M4 包与 12:32 的实验包均已被覆盖。

## 3. 真机实验记录（2026-12-29 上午，未写入正式结论）

环境：手机 GIA-AN00（Android 12）连相机热点 `DIRECT-auE1:ILCE-7C`，相机 `192.168.122.1`，固件 2.03；日志保存在 `/tmp/diag1.log` … `/tmp/diag7.log`（**/tmp，可能被清，关键结论已摘录在本文**）。

| 实验 | 做法 | 观察 | 判断 |
|---|---|---|---|
| `0x9209 [1]` 初始（diag5/6/7） | 握手完成后直接 `SDIO_GetAllExtDevicePropInfo [1]` | `0x2001 OK`，DataIn **2805B** = 8B 头（`recordCount=89, reserved=0`）+ 89 条记录，解析耗尽；之后再调（无变化时）返回 **8B**（`recordCount=0, reserved=0`） | ✅ **`[1]` 与 `[0]` 同样带 8 字节头**，只返回变化的属性（无变化 0 条）。已回填当时的 `docs/spec/05`（现见 `G:\git\sony-camera-protocol\docs\05-device-properties.md`） |
| `SDIO_SetContentsTransferMode(2,1,0)`（diag5/6） | remoteControl 会话就绪后发送（`selectType=2 REMOTE_DEVICE, mode=1 ON, additionalInfo=0`） | `0x2001 OK`；稍后收到 `0xC203 SDIE_ObjectPropChanged tid=0xFFFFFFFF params=[0]`；`0x9209 [1]` 返回 1 条，`0xD295 ContentsTransferEnableStatus` 从 0 → **1**；结束时 `(2,0,0)` 关闭也是 `0x2001 OK` | ✅ 该模式切换被相机接受并生效（注意：diag1 用 `(1,1,0)` 返回 `0x2013`；要用 `selectType=2`） |
| 卡内枚举（diag4/6） | 内容传输模式开启后调 `GetStorageIDs(0x1004)`、`GetObjectHandles(0x1007)`（storage 试 `0`、`0x80000001`、`0x00010001`）、`GetNumObjects(0x1006)` | 全部 `0x2013 StoreNotAvailable`，DataIn 0B；diag4 另试 `(2,1,0)` 前枚举同样失败；diag6 还看到属性刷新后累计 96 项（原 97 项中少 1 项） | ❓ **未闭环**：模式已开仍拿不到存储。可能原因：会话角色/时序（需在 `contentsTransfer` 会话或模式切换后新开会话？）、相机当前拍摄模式（见录像键实验）或需要 `0xC20C/0xC20D` 等事件/其他准备步骤；待对照参考实现 `ContentsTransferModeSetter`/`EnumResponseCode` 与 B3 抓包 |
| 删除（diag6） | `DeleteObject(0x100B, params=[0xFFFFFFFF])` 纯能力探测 | 等待 5s 超时 `0x2017`（TransactionException timeout），无响应 | ❓ 未得出「是否支持删除」结论；探测句柄 `0xFFFFFFFF` 可能让相机不应答，应用真实对象句柄测（且先能枚举） |
| 录像键（diag1–7） | `SDIO_ControlDevice(0x9207) params=[0xD2C8]` + DataOut `u16 LE` 值 `1=Up/2=Down`；多种序列：简单 Down+Up、Down 多次、Down 按住 4s 采样、Up 预释放 → Down → 采样 → Up 停止（diag7 每个序列 3 轮） | 所有请求均 `0x2001 OK`；采样 `MovieRecordingState(0xD21D)` 始终 0，`0x9209 [1]` 始终 0 条，除初始化期的 `0xC203` 外无新事件；diag2 曾见初始 `MovieRecordingState=3`（原因未明，之后均 0） | ❓ **未闭环**：请求被接受但无实际动作。高度怀疑相机当前不处于可录像状态/档位（属性显示 `Still Capture Mode=1`、`Exposure Program Mode` 等），或按键控制需要先切模式/特定会话或先 `SDIO_Connect` 后别的准备。**需用户看相机屏幕确认当前模式与是否有录像进行中** |
| `0x9209 [0]` 全量对照 | diag5/6 握手时 | 97 项；进入内容传输模式后 [1] 增量刷新显示 96 项（少 1 项） | 供后续分析 |

注意：diag3/4 曾向相机发过录像键 Down 并可能停留在按下/录像态；diag5/6/7 开始时 `MovieRecordingState=0` 且结束时未在录像，但**请用户检查相机屏幕**确认没有残留录像或模式异常（如异常可重启相机）。

## 3.5 M2 连接体验实现（2026-12-29 下午，离线全绿，真机验收 1/3 通过）

- 已按 `IMPLEMENTATION_PLAN.md` M2 与外参思路实现 M2-1～M2-5（决策 D24，见 `PROGRESS.md` §7）：
  - `camera_platform`：`bindCurrentWifiNetwork`/`requestCameraNetwork`（`WifiNetworkSpecifier` + 去 INTERNET capability）/MulticastLock/`NetworkCallback` 事件流 + Android 13+ `NEARBY_WIFI_DEVICES` 权限流。Dart `dart:io` Socket 走相机网络靠进程级 `bindProcessToNetwork`。
  - `app/lib/services/camera_discovery.dart`：直连 `192.168.122.1` 优先 + SSDP M-SEARCH。
  - `app/lib/data/{network_bridge,connection_controller}.dart`：权限→绑定→发现→握手→断线/回前台指数退避重连。
  - `app/lib/features/connect/connect_page.dart`：发现列表 / 手动 IP / 指定 SSID / 配对引导 / 探测日志折叠（M1 探测屏能力保留）。
- **离线验证**：Dart 145（当时）+ Python 23 全绿，debug APK 构建通过（Kotlin 编译验证）；后续真机验收 ① 通过（见 §0），②③ 待用户（AI 不声称真机通过）。

## 3.6 M3 取景与状态实现（2026-12-29，离线全绿；16:00 真机已见取景画面，余项待验）

- 已按 `IMPLEMENTATION_PLAN.md` M3 实现 M3-1～M3-3（决策 D26，见 `PROGRESS.md` §7）：
  - `packages/protocol/lib/src/liveview/`：`live_view.dart`（`0xFFFFC002`、三档 JPEG 解析 + `sublistView` 零拷贝）、`live_view_poller.dart`（33ms 最小间隔、队列长度 1 合并、连续错误预算、可取消 `Timer`、stop→start 不并发）、`camera_status.dart`（8 项状态标签与曝光/快门格式化）；`CameraSession.getObject(0x1009)`；`FakeCamera.objectPayloads`。
  - `app/lib/data/live_view_controller.dart`：`LiveSession`/`PairingLiveSession`（`Pairing` + `SocketTransport` 开独立持久会话）、`0xC203`/`0x4006` 合并刷新属性、`pause`/`resume`/`close`/`reconnect`。
  - `app/lib/features/liveview/live_view_page.dart`：取景画面（`Image.memory(gaplessPlayback)`）+ 状态栏 8 chip + 生命周期 + 刷新按钮；连接页 `connected` 后「进入取景」。
- **离线验证**：protocol 117、protocol_replay 9、device 5、app 22、camera_platform 6、Python 23 全绿，各包 analyze 无问题。
- **真机观察（16:00）**：用户重连后已能看到取景画面；但轮询失败此前被 UI 吞掉（`5be2ec7` 修复：错误上浮 + 等待界面显示最后一条日志 + `[live]` logcat），首错原因未留存。**三项验收标准尚未逐项确认**（相机没电），AI 不声称真机通过。
- 真机验收做法：构建安装 debug APK（见 §5）→ 手机连相机热点 → 连接页握手成功 → 点「进入取景」→ 观察：① 画面连续刷新（期望 ≥10fps）；② 在相机上切曝光模式/转光圈/改快门，底部状态栏跟随；③ 切到后台再回前台不黑屏、画面恢复。注意取景页会重新走一次握手开会话（连接页探测会话已关闭），真机若出现会话/重连问题先看 `[probe]` 与控制器日志。
- 已知取舍：PTP 单会话下取景页不能与其它会话并存；实时解码首版未下放 isolate，如卡顿先把 `Image.memory` 换 `ImmutableBuffer`/`compute`。

## 3.7 M4 拍摄与录像实现（协议层 2026-12-29 + App 层 2026-12-30，离线全绿，真机待验）

- 已按 `IMPLEMENTATION_PLAN.md` M4-1～M4-4 完成**协议层**（决策 D27，见 `PROGRESS.md` §7）：
  - `capture/shooting_controller.dart`：`captureStill` 顺序 `S1↓ 160ms → S2↓ 80ms → S2↑ → 40ms → S1↑ → 60ms`（参照 SonyCompanion `triggerShutter`），失败也尽力释放；`halfPress`/`releaseHalfPress`/`requestOneShooting`；可选 PostView 拉取，预览失败不否定快门。
  - `capture/recording_controller.dart`：`MovieRecButton(0xD2C8)` 80ms 点按 + `0xD21D` 状态确认（事件唤醒 + 200ms 轮询），返回是否经事件确认；已处于目标状态不发按键。
  - `capture/property_controls.dart`：`PropertyControl.describe`（枚举/Range 可选值）、`PropertyEditor.validate/write`（能力探测 + 校验 + `0x9205` 写后确认）、`formatPropertyValue`。
  - `capture/post_view.dart`：`ShootingFileInfo(0xD215)` + `GetObjectInfo(0xFFFFC001)` + `GetPartialObject(0x101B)` 512KiB 分片、4MiB 上限。
  - `capture/property_watcher.dart`（事件 `0xC203/0x4006/0x400D` 唤醒 + 轮询兜底）、`capture/capture_exception.dart`（阶段/码/中文提示）。
  - 基础层：`DevicePropertyRecord.writeBlockReason/selectableValues/validateWrite`；`CameraSession.setProperty/getPartialObject`；`FakeCamera` 支持拒绝注入与调用记录。
- **App 层（2026-12-30，决策 D28）**：
  - `packages/protocol/lib/src/capture/capture_session.dart`：窄接口 `CaptureSession`，`CameraSession implements CaptureSession`，五个控制器/工具改依赖接口。
  - `app/lib/data/live_view_controller.dart`：`LiveSession implements CaptureSession`，新增 `LiveViewController.session` 与 `refreshStatus()`（写入参数后刷新状态栏）。
  - `app/lib/data/capture_controller.dart`：`CaptureController` 封装 `ShootingController`/`RecordingController`/`PropertyEditor`，状态 `isCapturing/isRecordingBusy/isRecording/recordingSeconds/postView/captureMessage/recordingMessage`，方法 `captureStill()/toggleRecording()/writeProperty()/dismissPostView()`；参数面板 8 项：拍摄模式/ISO/光圈/快门/曝光补偿/白平衡/对焦模式/对焦区域（`kParameterPanelCodes`）。
  - `app/lib/features/liveview/live_view_page.dart`：底部控制条（参数 `open-params`、录像 `record-button` + `recording-indicator`、快门 `shutter-button`）、消息条、PostView 预览 `AlertDialog`；会话重连后自动重建并释放 `CaptureController`。
  - `app/lib/features/liveview/property_panel.dart`：`PropertyPanel`（只读项显示 `writeBlockReason`，点选弹 `SimpleDialog` 走 `PropertyEditor.write` 并显示确认/失败结果）；`app/lib/l10n/tables.dart` 补词条。
  - 修复：`PropertyWatcher`/`RecordingController` 的 `await sub.cancel()` 在 `flutter_test` 假异步区永不完成，改为 `unawaited(sub.cancel())`。
- **离线验证**：protocol 133（`capture_test.dart` 16 个）、replay 9、device 5、app 33（`capture_controller_test.dart` 11 个）、camera_platform 6、Python 23 全绿，各包 analyze 无问题。**未做真机验收**（AI 不声称真机通过）。
- **未做 / 待真机确认**：M4 真机验收（真实拍一张含 PostView 预览；录像 10s 起停；改 3 个参数相机确认）；`RequestOneShooting` 发送值 `Down(2)`、AF 模式/区域枚举的 A7C 实值待真机确认。
- 下一步：debug APK 已于 2026-12-30 15:51 装机（`a8726c6`）；等用户真机验收（先补 M3 三项，再做 M4），通过后进入 M5 卡内浏览与下载。

## 3.8 连接体验修复：按索尼 SSID 规律检测相机热点 Wi-Fi（2026-12-30 16:00，D29）

- 问题：原连接页「重新探测」只探测 `192.168.122.1:15740` 与 SSDP，手机未连相机热点时无结果，也不能列出附近 Wi-Fi；用户希望按索尼热点命名规律自动找到相机。
- 实现：`camera_platform` Kotlin 新增 `scanWifiNetworks`/`hasWifiScanPermissions`/`requestWifiScanPermissions`（`WifiManager.startScan` + `getScanResults`，需 `ACCESS_FINE_LOCATION` 且系统定位开启；错误以 `error` 码返回）；Dart `CameraPlatform` 加 `WifiNetworkInfo`/`WifiScanOutcome`/`WifiScanError`；`CameraDiscovery.isSonyCameraSsid` 匹配 `^DIRECT-[0-9A-Za-z]{2,8}[:：](.+)$` 且机型以 `ILCE/ILCA/DSC/ZV/FX/NEX/SLT` 开头（或含 `ILCE-7C`），`rankCameraWifiNetworks` 目标机型优先、信号强优先；`ConnectionController.scanWifi()` 给出权限/定位/Wi-Fi 关闭的中文提示；连接页新增「检测相机 Wi-Fi」按钮、疑似相机热点卡片、密码弹窗，点选连接后自动 `discover` 并连接唯一端点；Manifest 补 `ACCESS_FINE_LOCATION`/`CHANGE_WIFI_STATE`。
- 验证：离线 app 39 / camera_platform 7 / protocol 133 / replay 9 / device 5 / Python 23 全绿；新 APK 已装手机（16:01）。**真机待用户验证**：打开手机定位（并授权定位权限）→ 相机开启「使用智能手机控制」停在等待连接界面 → 点「检测相机 Wi-Fi」→ 应看到 `DIRECT-auE1:ILCE-7C` → 点选输入相机屏幕上的密码（若无密码留空）→ 连接成功后自动发现并握手。注意：Android 10+ 扫描 Wi-Fi 必须开定位服务，这是系统限制；若相机热点是隐藏网络则扫描不到，可回退「指定 Wi-Fi」手输 SSID。

- **修复（2026-12-30 16:11）**：首次点「检测相机 Wi-Fi」授权定位闪退（插件权限回调 `Reply already submitted`：方法通道在异步权限请求时多回复了一次，已修，Android 13+ `NEARBY_WIFI_DEVICES` 同样受益）；选热点输密码后红屏 `_dependents.isEmpty`（`_JoinWifiDialog` 的 `TextEditingController` 在对话框退场动画结束前被 dispose，已改为 StatefulWidget 在 State.dispose 释放）。新 APK 已装手机（16:11），待用户复测「检测相机 Wi-Fi → 选热点 → 输密码 → 握手」。

- **修复（2026-12-30 16:30，D30）**：真机拍照后提示「已拍摄，但预览获取失败（等待 0xD215 超时）」。根因：`0xD215` 低 15 位是待取文件数量不是文件 ID，且 A7C 上不一定置 bit15；PostView 可用性应以 `GetObjectInfo(0xFFFFC001)` 为准（空闲 OK+空数据，拍完有 ObjectInfo）。已改为轮询 GetObjectInfo + 拍前快照去旧 + 分片下载，弹窗显示文件名；新 APK 已装手机（16:30），待用户复测。

## 3.9 PostView 复测复盘与首要问题：遥控快门未生效（2026-12-30 16:37–16:45，D31）

**真机日志（16:37 诊断包，`adb logcat --pid` 抓 `[cap]`/`[live]`；手机 GIA-AN00，相机 A7C 2.03「使用智能手机控制」模式，App 会话为 `SessionMode.ptp` = `OpenSession(1)`）**

| 时间 | 日志/事实 |
|---|---|
| 16:41:12.891 | `[live] 取景已启动：GetObject(0xFFFFC002) 每 33ms 轮询` |
| 16:41:14.418 起 | `[live] 取景帧失败（1/15）：GetObject：AccessDenied (0x200f)`，直到 16:43:06 每一帧都失败（间隔 2 秒截两张屏 md5 完全一致 → 手机画面是冻结旧帧） |
| 16:41:17.584 | `[cap] 拍前 PostView 快照：无（GetObjectInfo：对象尚未生成（相机返回空数据））` |
| 16:41:18.605 | `[cap] 快门释放完成（S2 响应 0x2001）` —— 只是控制指令被接受 |
| 16:41:18.676 ~ 16:41:26.765 | 28 次探测 `GetObjectInfo(0xFFFFC001)` 全部 OK+空数据；`[cap] PostView 超时：探测 28 次，0xD215=0x0000` |
| 16:43:10.942 | 相机主动断开 TCP（`SocketException: Software caused connection abort`），手机回到家里 Wi-Fi `JH5`；用户确认期间相机未关机 |
| 用户确认 | **相机没有拍出照片**：无快门声、回放无新图、相机无错误提示；相机自身屏幕一直显示实时取景 |

**结论与纠正**
- 16:34 那次“实拍成功出片”只有控制命令响应 OK，并没有用户确认相机出片；D30 记录的“A7C 不置 `0xD215` bit15”**证据不成立**（当时根本没拍出照片，`0xD215=0x0000` 是正确状态）。当时的 `docs/spec/07` 已同步更正（现见 `G:\git\sony-camera-protocol\docs\10-hardware-and-verification.md` 的核实状态节）。
- 当前阻塞排序：① 遥控快门不生效（最高优先，先让相机真的拍出照片）；② 取景 `GetObject(0xFFFFC002)` 长时间 `AccessDenied`（按快门前就发生，与 PostView 无关）；③ PostView；④ 录像键（2026-12-29 实验同样“命令 OK 无动作、`0xD21D` 始终 0”，**与①同症状，应一起查**）。
- 官方 App 反编译源码（`/home/edo/imedecode/decompiled/sources/com/sony/playmemories/mobile/ptpip/`，只读事实，禁止拷代码进仓库）核对结果：
  - 快门编码与我们一致：`SDIO_ControlDevice (0x9207)`，params `[controlCode]`（`0xD2C1` S1 / `0xD2C2` S2 / `0xD2C7` RequestOneShooting / `0xD2C8` MovieRecButton），DataOut `u16 LE`，`Down=2`、`Up=1`（`base/transaction/SDIO_ControlDevice.java`、`EnumControlValue.java`、`PtpIpClient.pressButton/releaseButton`）。
  - 初始化：`initialization/Initializer.java` 在 `OpenSession(1)` 与 `SDIO_OpenSession [1, functionMode]`（`EnumFunctionMode.REMOTE_CONTROL_MODE=0` / `CONTENTS_TRANSFER_MODE=1`）之间按 `mIsMtpEnabled` 二选一；随后同我们一样 `SDIO_Connect(1,0,0)` → `(2,0,0)` → `SDIO_GetExtDeviceInfo(300)` → `(3,0,0)`。
  - PostView（`postview/PostViewStream.java` 等）：完全由属性 `ShootingFileInfo (0xD215)` 变化事件驱动——`bit15=1` 才算 prepared，才发 `GetObjectInfo(-16383 = 0xFFFFC001)`；`GetPartialObject [-16383, offset, size]` 每片 512 KiB；下载完成或取消后发 `SDIO_FreeObjectHandle (0x920C)`。**官方 App 不会在 `0xD215` 未置位时轮询 GetObjectInfo**。`EnumObjectHandle` 名称：`0xFFFFC001 Still`、`0xFFFFC002 LiveView`、`0xFFFFC003 PostView`、`0xFFFFC004 CameraSettingFile`、`0xFFFFC005 FtpSettingFile`（官方 PostView 实际仍用 `-16383` 即 `0xFFFFC001` 取图）。
- **下一步排查假设（未验证，按性价比排序）**：
  1. **相机侧拍摄条件**：确认相机模式转盘不在视频档/S&Q、不在回放/菜单、无“无法拍摄”类提示；试相机屏幕“使用智能手机控制”等待连接界面重新连接；试在相机上把自动检视/省电等恢复默认。
  2. **会话是否被旧连接占用/模式不对**：取景页会重新握手开会话，确认连接页探测会话已 `CloseSession` 且相机只保留一条会话；对比 `SessionMode.ptp`（`OpenSession(1)`）与官方 `SDIO_OpenSession(1,0)`（`remoteControl` 模式）分别试快门；确认无并发 `GetObject` 取景轮询阻塞控制事务（可先停取景轮询再按快门做 A/B）。
  3. **`RequestOneShooting (0xD2C7)` 单拍路径** vs S1/S2 组合；以及先 `S1 Down` 等 AF 完成（相机屏幕对焦框变绿）再 `S2 Down` 的更长半按时间（官方 UI 半按是用户按住直到合焦，不固定 160ms）。
  4. **事件/属性确认拍摄是否真的发生**：按快门前记录 `0xD215`、`Still Capture Mode`、`Focus Indication`，按后监听 `0xC203` 与 `0xD215` 是否变为 `0x8001`/`0x8002`。
  5. 取景 `AccessDenied`：检查 `LiveViewPoller` 轮询与相机状态（按快门前 1.5 秒即开始拒绝），必要时对比官方 liveview 类（`liveview/`）的请求节奏/暂停恢复逻辑。
- 16:37 装的诊断包只加了日志（`PostViewClient.snapshot/waitAndFetch onLog`、`ShootingController` 快门释放结果日志），离线 protocol 134 全绿。

## 4. 下一步建议（按优先级）

**给下一位 AI 的接手清单（先做这几步）**

1. `git pull`（`origin/main` 应为本次文档提交之上的最新；本次提交含 D31 诊断日志 + 文档）→ 读 `AGENTS.md`、`devdocs/PROGRESS.md`（D30/D31 与 §7 最新条）、本文 §3.7～§3.9。
2. **当前唯一主线：查“遥控快门不生效”**（见 §3.9）。相机用户侧正常实时取景，但 `S2 响应 0x2001` 后无快门声/无照片/无错误；录像键也是同症状。先按 §3.9 假设 1→5 排查（相机拍摄条件 → 会话/模式 → `RequestOneShooting`/长半按 → 事件确认 → 取景 AccessDenied）。**不要先改 PostView**：目前没有任何一次成功拍出照片的真机样本，PostView 现象都是“没照片所以没预览”。
3. 找到能真机拍出照片的控制序列后：① 恢复/验证 `0xD215` 事件驱动的 PostView（官方 App 事实见 §3.9：`0xD215` bit15 变化 → `GetObjectInfo(0xFFFFC001)` → `GetPartialObject` 512KiB 分片 → 完成/取消 `SDIO_FreeObjectHandle (0x920C)`；我们当前是 200ms 轮询 GetObjectInfo，可保留为兜底但应与 `0xD215` 一致）；② 再验录像 10s 起停、参数面板改 3 项；③ 回填 `G:\git\sony-camera-protocol\docs\05-device-properties.md` / `07-liveview.md`、`08-media-transfer.md` 与 `PROGRESS.md` M4 行。
4. 手机上的 APK：2026-12-30 16:37 debug 包（含 D31 诊断日志，`lastUpdateTime 16:37`）。`adb logcat -d --pid=$(adb shell pidof dev.fiftyni.image) | grep 'flutter :'` 可直接取 `[cap]`/`[live]` 日志（先 `adb logcat -c` 再复测更干净）。
5. 暂时无法上真机时：不要空等——可先读官方 App 反编译中 `button/`、`liveview/`、`initialization/` 相关类核对请求级差异（只记协议事实），或做 M5 设计预备（`GetStorageIDs`/`GetObjectHandles` 此前 `0x2013` 未闭环，需等智能控制模式可用后重测）。
6. 改代码后按 §5 命令跑全仓库离线回归并更新 `PROGRESS.md` 指标；需要新 APK 时由当前有构建环境的机器构建（本机 `/tmp/50ni-build` 副本与缓存仍在；若换机按 §5 重建）。

1. ~~**先清理未提交代码并落一个可回退的提交**~~（已完成，见 PROGRESS §7）：
   - `connect_page.dart` 的 `runExperiments: true` 改回 `false` 或改成仅 debug 菜单触发（不要把自动实验留在正常连接路径）。
   - `diagnostics.dart`：把 `_contentsTransferBody` 接回 `runAll`（受 `deleteTestObject` 控制）或整体移到 `tool/`/独立调试入口；去掉 `ignore: unused_element`。
   - 给新 API 补单测：`PtpObjectInfo` encode/decode 往返与格式名、`CameraSession.executeRaw/getStorageIds/getObjectHandles/getObjectInfo/deleteObject/controlDevice/setContentsTransferMode`（`FakeCamera` 需补对应操作响应分支，支持 DataIn u32 列表与 DataOut 校验）、`CameraDiagnostics` 至少覆盖 `refreshIncremental` 头解析与 `[1]` 空结果 0 条。
   - 全仓库回归（`protocol`/`protocol_replay`/`device`/`app`/`camera_platform` + `python3 -m unittest discover -s tools`），更新 `PROGRESS.md` 指标与流水后提交。
2. **闭环 B2 ②③④（需要用户配合看相机 + 手机连相机热点）**：
   - **先核对操作码（最省事）**：`GetDeviceInfo` 的 31 个操作码是否含 `0x923B`–`0x923E`（RemoteTransfer，见 `docs/REFERENCE_PROJECTS.md` §1.2/§5）；若含，优先试 RemoteTransfer（不发 `0x9212`、不锁相机，`0x923B` 日期 → `0x923C` 列表 → `0x923E` 预览 → `0x923D` 4MB 分片下载，末片置 `1<<31`）。
   - **录像键**：先让用户确认相机 `0x500E ExposureProgram` 处于视频档（参考 SonyCompanion 的 `0x500E` 低 16 位判定，按 A7C 实测值集合核对）；注意 A7C 的 `0xD21D Movie Recording State` 是 `Range 0..2` 且 `DispOnly`、`0xD21F` 是 FELock 指示（不是 6700 的录像状态），不要照搬 6700 属性语义。
   - 让用户确认相机当前拍摄模式（建议手动切到 **视频/电影模式** 或正常拍摄档位，检查 `MENU → 网络 → 使用智能手机控制` 设置与屏幕是否有录像进行提示），再重跑录像键实验；若仍无效，试 `ControlCode.s1Button(0xD2C1)`/`s2Button(0xD2C2)` 对比按键控制是否整体失效，或试 `SDIO_ControlDevice` 值 `1`/`2` 语义是否反了（参考 `SDIO_ControlDevice.java`、`MovieRecMode.java`）。
   - 卡内枚举：核对 `SDIO_SetContentsTransferMode` 的参数顺序/会话模式是否真为 `selectType=2` 且应使用 `contentsTransfer` 专用会话（`SessionMode.contentsTransfer`：`SDIO_OpenSession(1,0/1,1)`）；模式开启后尝试重开命令会话再 `GetStorageIDs`；必要时等 B3 抓官方 App 的「浏览卡内」流程对照 `ContentsTransferModeSetter.java`。
   - 删除：拿到真实 object handle 后测 `DeleteObject`；不要再用 `0xFFFFFFFF` 探测。
   - 若真机方向卡住，别阻塞：把实验结论以「待验证/未知」记入 `docs/A7C_CAPABILITY.md` §5 与 `PROGRESS.md` R2，转去 M2。
3. **B3 三段抓包**（等用户按 `devdocs/capture-manual.md` 执行；笔记本热点中继），产出实测 fixture 入库。
4. **M2 三项真机验收（① 已通过，②③ 待用户执行，回填 `PROGRESS.md` M2 行）**：安装新 debug APK（`/tmp/50ni-build/app/build/app/outputs/flutter-apk/app-debug.apk`），手机连相机热点 `DIRECT-xx:ILCE-7C`：① ✅ 打开 App 自动发现 `192.168.122.1:15740` 并握手成功（App 显示「握手成功 · 当前阶段：connected」，属性表 96 项/可写 30）；② 断开 Wi-Fi 再连回，观察是否自动重连成功；③ 拒绝 `NEARBY_WIFI_DEVICES` 权限，确认有可读降级提示且手动 IP 仍可用（本机 Android 12/SDK 31 无此权限项，可跳过或换机验证）。若发现列表未出现，可直接用「手动连接」填 `192.168.122.1`；若 SSDP 无响应，直连探测仍应工作。
5. **M3 取景与状态**（✅ 实现完成，离线全绿；真机已确认能显示取景画面，**帧率/模式跟随/回前台待相机充电后验收**，见 §3.6）：LiveView `GetObject 0xFFFFC002` 轮询（33ms 节流、帧队列长度 1、JPEG 经 `Image.memory` 显示）、状态栏 8 项、生命周期暂停恢复；验收口径：取景 ≥10fps、相机模式切换 UI 跟随、回前台不黑屏。验收通过后进入 M4 真机验收。
6. **M4 真机验收**（实现完成但**真机未通过**，见 §3.7 与 §3.9）：当前卡在“按快门相机不拍”，先解决快门触发；之后验收口径：真实拍一张（用户确认有快门声+回放有新图+取景页弹 PostView 预览）；录像 10s 起停成功且 `recording-indicator` 与相机状态一致；参数面板改 3 个参数并在相机上确认生效。同时核对 AF 模式/区域枚举 A7C 实值。

## 5. 环境与常用命令

```bash
export JAVA_HOME=$HOME/opt/jdk-17 ANDROID_HOME=$HOME/android-sdk ANDROID_SDK_ROOT=$HOME/android-sdk
export PATH=$HOME/flutter/bin:$HOME/flutter/bin/cache/dart-sdk/bin:$JAVA_HOME/bin:$HOME/android-sdk/platform-tools:$PATH
export NO_PROXY=localhost,127.0.0.1 no_proxy=localhost,127.0.0.1
# 若需 Gradle 代理（本机环境变量里有代理端口）：GRADLE_OPTS="-Dhttp.proxyHost=127.0.0.1 -Dhttp.proxyPort=<port> -Dhttps.proxyHost=127.0.0.1 -Dhttps.proxyPort=<port>"
```

- **Dart/Flutter 测试**：`cd packages/protocol && dart analyze && dart test`；`cd app && flutter analyze && flutter test`；Python：`python3 -m unittest discover -s tools`。
- **APK 构建（本机 FUSE 限制，必须走 /tmp 副本）**：`rsync` 仓库到 `/tmp/50ni-build`（排除 `build/ .dart_tool/ .git/ .gradle`）→ `ln -s /media/edo/data/git/phonekit /tmp/phonekit` → 编译 `/tmp/nofutimes.so`（覆盖 `futimes/futimesat/futimens` 为 no-op）→ 在 `/tmp/50ni-build/app` 执行 `LD_PRELOAD=/tmp/nofutimes.so flutter build apk --debug` → `adb install -r build/app/outputs/flutter-apk/app-debug.apk`。**当前 `/tmp/50ni-build` 存在（约 1.1 GB），收尾可删**。
- **真机日志**：`adb shell am force-stop dev.fiftyni.image; adb logcat -c; adb shell monkey -p dev.fiftyni.image -c android.intent.category.LAUNCHER 1; sleep 20; adb logcat -d -s flutter:I | grep "\[probe\]" > /tmp/diagN.log`。手机序列号已脱敏（当前 adb 在线）；连相机时手机 `192.168.0.7` → 相机 `192.168.122.1`。
- 设备描述：`curl http://192.168.122.1:64321/DigitalImagingDesc.xml`（需手机在相机热点下，本机不可直达）。

## 6. 参考与红线

- 协议事实只读参考：`/home/edo/imedecode/decompiled/sources/com/sony/playmemories/mobile/ptpip/`（`base/packet/EnumOperationCode.java`、`EnumResponseCode.java`、`EnumEventCode.java`、`base/transaction/SDIO_ControlDevice.java`、`SDIO_SetContentsTransferMode.java`、`mtp/ContentsTransferModeSetter.java`、`ptpipremotecontrol/controller/shoot/mode/MovieRecMode.java` 等）与 `/home/edo/imedecode/docs/PTP_IP_PROTOCOL.md`。
- **clean-room 红线**：反编译产物/源码片段不得进仓库或提交；协议事实统一整理在 `G:\git\sony-camera-protocol`（见 `AGENTS.md` §7.3），本仓库只保留 `docs/A7C_CAPABILITY.md` 等决策与能力文档。
- 进度只写 `devdocs/PROGRESS.md`；文档维护约定见 `AGENTS.md`。
- 不要提交 `captures/` 原始抓包、真实 GUID/序列号/LiveView URL 查询串（脱敏见 `tools/redact.py`）。
