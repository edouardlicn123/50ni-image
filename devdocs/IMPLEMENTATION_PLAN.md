# 50ni-image · 实施计划（V1：A7C）

> 输入：`../docs/OPEN_SOURCE_APP_PLAN.md`（路线与拍板）、`../docs/A7C_CAPABILITY.md`（测试机能力边界）、
> `design/00-ui-stack-decision.md`（**UI 栈与协议层语言决策：方案 B = Flutter UI + 纯 Dart 协议层**）、
> 外部只读参考 `/home/edo/imedecode/docs/PTP_IP_PROTOCOL.md`（协议规格）、`/home/edo/imedecode/docs/CODE_DESIGN.md`（设计参考）、
> `/home/edo/imedecode/ptpip_enums.json`（枚举数值）。**这些外部报告不进本仓库**（clean-room 红线，见根目录 `AGENTS.md`）。
> 本文是**可执行计划**：范围、架构、里程碑、验收标准、风险、排期。
> 状态（2026-12-29 更新）：M0 余项等用户（B2 ②③④、B3 抓包）；M1 完成；M2/M3 实现完成（真机部分验收）；M4 实现完成（App 层已接入，离线全绿，真机待验）。进度实时状态见 `PROGRESS.md`。

---

## 1. 目标与范围

### 1.1 V1.0 要做成什么

一个 **Apache-2.0 的 Android App**，让用户用手机连上 A7C，完成：

1. **连**：自动发现 / 手动 IP → 配对 → 建立 PTP/IP 会话
2. **看**：LiveView 实时取景 + 电池/存储/拍摄模式状态
3. **控**：快门（半按/全按）、录像起停、曝光/对焦/白平衡等参数读写
4. **取**：卡内浏览（缩略图网格、Photo/Video 过滤）、下载 JPEG/ARW/视频（分片 + 断点续传 + 后台队列）、删除（待 M0 确认）
5. **自适应**：所有功能由能力探测驱动，不支持的项明确置灰并说明原因

### 1.2 非目标（V1 不做）

| 不做 | 原因 |
|---|---|
| 上传图片到相机 | A7C 无此能力 |
| 云端/账号/同步 | 与「开源本地工具」定位无关 |
| 多机同时控制 | V2 |
| 其它机型兼容性承诺 | 仅 A7C 实测；靠能力探测不崩，但不承诺 |
| iOS / 桌面端 | V2 再评估（协议层是纯 Dart 包，为跨平台复用留了口） |
| USB PTP 控制 | V1 的 USB 只做 MTP 读卡；PTP-USB transport 留接口 |

### 1.3 前置约束（来自 A7C 实测，决定设计）

| 约束 | 设计含义 |
|---|---|
| 发现走 UPnP + HTTP 64321（`/dd.xml`、`/DigitalImagingDesc.xml`） | M2 要同时支持 SSDP 发现与手动 IP |
| PTP/IP over TCP 15740，命令/事件两条连接 | 传输层必须是双连接；事件通道独立异步读循环 |
| `X_PTP_PairingNecessity=Necessary`，随机 GUID 被 `Init_Fail` 拒 | 配对是独立功能（M1），GUID 持久化；首次配对路径待 M0-1 确认 |
| 「智能控制」与「PC Remote」互斥；前者可浏览旧片(JPEG)，后者可 RAW 只能拿最新一张 | V1 就做**双模式**：`ControlMode` 抽象，两种会话；UI 明确提示当前能做什么 |
| Wi-Fi 实测 ≈0.95 MB/s | 浏览只加载缩略图；下载队列 + 进度 + 断点续传；下载 RAW 建议 USB |
| 相机 AP 无外网 | 必须 `requestNetwork` + `bindProcessToNetwork`（M2 的网络底座） |
| 协议为明文 TCP | 不做传输加密（协议本身如此），在 UI 注明 |

---

## 2. 技术选型

| 项 | 选择 | 理由 |
|---|---|---|
| 语言 / UI | Dart 3.6+ · Flutter 3.27+（Material 3） | 单语言全栈；复用 phonekit 的 UI 基座与现有 Flutter 经验（D11） |
| UI 基座 | `/media/edo/data/git/phonekit`（path 依赖，后续可改 git 依赖） | 主题 / 通用 widgets / l10n 引擎 / 权限基座；其 watermark、docx、xlsx、gps 等业务模块不使用 |
| 异步 / 状态 | Dart `async`/`Stream`/`Isolate`；`ValueNotifier` / `ChangeNotifier` + `StreamController` | 与 phonekit 的 ValueNotifier 风格一致，不额外引三方状态管理库 |
| 协议层 | `packages/protocol`：**纯 Dart 包** | 不依赖 Flutter / 平台 API；**零第三方依赖**；`dart test` 可离线回放 |
| 平台胶水 | `camera_platform`：本地 Flutter 插件（Kotlin/Android，`MethodChannel`/`EventChannel`） | 只做系统能力：网络绑定、`MulticastLock`、前台 Service、MediaStore、权限、USB MTP；**不写协议逻辑** |
| 网络 | `dart:io` `Socket` / `RawDatagramSocket` + `camera_platform` 的进程级网络绑定 | 协议是裸 TCP；SSDP 组播需要原生 `MulticastLock` |
| 持久化 | `shared_preferences`（设置、GUID） + `path_provider`（队列状态、`.part`） + MediaStore（成品） | 轻量，避免数据库迁移负担 |
| 后台 | 前台 Service（`camera_platform`，Kotlin，`dataSync` + 通知） | Android 14+ 约束；下载期间保活 |
| 图片 | Flutter `Image.memory` / `RawImage` + 自建缩略图内存/磁盘缓存 | 不引 Android-only 的 Coil；取景帧自行控制队列 |
| 测试 | `dart test`（packages）+ `flutter test`（app）+ JSONL 回放 fixture | 无相机也能回归协议层 |
| 构建 | Flutter 3.27 / Dart 3.6；AGP / Gradle 随 Flutter 模板；`minSdk 26`，`targetSdk 35` | 覆盖主流设备；本机工具链见 `AGENTS.md` §8 |
| 许可证 | Apache-2.0；`NOTICE` 声明与 Sony 无关 | 拍板 5 |

**依赖红线**：`packages/protocol` 包**零第三方依赖**（仅 Dart SDK，不依赖 Flutter）；`camera_platform` 不含协议层逻辑。

---

## 3. 架构

### 3.1 模块划分

```
50ni-image/
├── AGENTS.md                 # 给 AI/协作者的工作约定与红线
├── README.md
├── docs/                     # 对外文档：决策记录、能力评估、脱敏后的协议规格（spec/，待补）
├── devdocs/                  # 开发内部文档：本计划、PROGRESS.md（进度）、design/（决策与设计）
├── packages/
│   ├── protocol/             # 纯 Dart（零第三方依赖，不依赖 Flutter）
│   │   ├── lib/src/packet/        # 8B 包头编解码、全部包类型(1..14)
│   │   ├── lib/src/transaction/   # Operation 请求/响应/数据三阶段、事务表、超时重试
│   │   ├── lib/src/sdio/          # 0x92xx 私有操作、属性数据集编解码、ControlDevice
│   │   ├── lib/src/event/         # 事件通道解析（0xC2xx / 0x4000 段）
│   │   ├── lib/src/session/       # 会话状态机（握手 → 初始化 → Ready → 断开）、GUID 持久化与配对
│   │   ├── lib/src/transport/     # Transport 抽象 + SocketTransport（dart:io）
│   │   └── lib/src/model/         # 33 操作码/37 响应码/26 事件码/139 属性码等枚举与值对象
│   ├── protocol_replay/      # 纯 Dart：把 JSONL fixture 当“假相机”，供单测与离线调试
│   └── device/               # 纯 Dart：DeviceProfile(A7cProfile) + 能力探测结果模型
├── camera_platform/          # 本地 Flutter 插件（Kotlin/Android）：网络绑定、MulticastLock、前台服务、MediaStore、权限、USB MTP
├── app/                      # Flutter App
│   ├── lib/data/             # CameraRepository、状态流、下载队列、设置持久化、CameraBackend 装配
│   ├── lib/features/         # connect / liveview / capture / gallery / settings / diagnostics
│   ├── lib/theme/            # phonekit 主题接入 + 相机暗色/沉浸式样式
│   └── lib/main.dart
├── tools/
│   ├── pcap2fixture.py       # pcap → JSONL fixture（离线）
│   └── redact.py             # 抓包脱敏（GUID / MAC / 序列号）
└── captures/                 # 原始抓包（.gitignore，不入库）
```

**依赖方向**：`app → camera_platform（系统能力）`、`app → device → protocol`；`protocol_replay` 仅在测试中使用；`protocol` 不反向依赖任何模块；`features/` 之间不互相 import（通过 `data/` 的 repository 通信）。

### 3.2 核心抽象（先定接口，再填实现）

| 抽象 | 职责 | 关键方法/状态 |
|---|---|---|
| `Transport` | 字节流通道（TCP 真机 / Replay 假相机） | `connect() / send(Uint8List) / Stream<Uint8List> receive / close()` |
| `PtpIpCodec` | 包编解码 | `decode(header+body): Packet` / `encode(Packet): Uint8List` |
| `TransactionEngine` | 事务调度 | `Future<Result> submit(operation, params, data?)`（内部 tid/超时/重试） |
| `EventChannel` | 事件分发 | `Stream<CameraEvent> events` + Probe 应答 |
| `CameraSession` | 会话状态机 | `State: Idle / Handshaking / Initializing / Ready / Busy / Failed / Closed` |
| `CameraBackend` | 后端抽象（未来 CrSDK / USB 可替换） | `discover / connect / liveview / events / props / gallery / transfer` |
| `DeviceProfile` | 机型差异点 | `A7cProfile`: 初始化序列差异、分片步长 1MB、引导文案 |
| `Capability` | 能力探测结果 | `prop(code): PropCapability?`（值域、可写、当前值） |
| `CameraRepository` | 面向 UI 的单一入口 | `state: ValueListenable<CameraState>`、`capture()`、`setProp()`、`browse()`、`download()` |
| `CameraPlatform` | `camera_platform` 插件的 Dart 门面 | 网络绑定 / MulticastLock / 前台服务 / MediaStore / 权限 / USB MTP |
| `ControlMode` | 会话模式 | `SmartphoneControl` / `PcRemote` / `UsbMtp` |

### 3.3 会话状态机（协议层）

```
Idle → Discovering → Handshaking(InitCommandRequest/Ack)
    → EventConnecting(InitEventRequest/Ack)
    → Initializing: SDIO_OpenSession → SDIO_Connect[1] → [2] → GetExtDeviceInfo
                    → SDIO_Connect[3] → GetAllExtDevicePropInfo
    → Ready ⇄ Busy
    → Failed(reason) → 退避重连（1s/2s/4s，>7 次失败停）
    → Closed
```

### 3.4 并发模型（Dart / Flutter）

- 协议核心跑在主 isolate 的事件循环：两条 TCP 连接各用 `Socket` 异步流读取；事务全部以 `Future` 暴露，同一时刻仅允许 1 个在途事务（相机侧串行）
- 事件流用 `StreamController.broadcast`；UI 用 `ValueListenableBuilder` / `StreamBuilder`（与 phonekit 风格一致）
- LiveView 帧队列长度 1（只保留最新帧，丢旧帧）；JPEG 解码交给 Flutter 引擎，避免阻塞 UI
- 下载队列单独串行（避免和事务抢带宽；A7C 的 1MB/s 经不起并发）；分片写入走异步文件 I/O，必要时下放 `Isolate.run`；断点状态持久化
- 后台保活由 `camera_platform` 的前台 Service 承担；平台调用经 `MethodChannel` / `EventChannel`，Dart 侧不直接触碰 Android API

---

## 4. 里程碑

> 估算以「AI 编码 + 用户真机验证」的节奏给，每个里程碑结尾要用户做一次真机 smoke（清单随里程碑给）。

### M0 · 验证与回放底座（约 3 天）

| # | 任务 | 产出 |
|---|---|---|
| M0-1 | 用户执行 4 项实机验证（配对入口 / 卡内枚举 / DeleteObject / 录像键），记录结论 | `A7C_CAPABILITY.md` §5 回填 |
| M0-2 | 抓 3 组包：握手全序列、拍+录、下载（缩略图 + 原图） | `captures/*.pcapng`（脱敏后入库） |
| M0-3 | `pcap2fixture.py` + `redact.py` | 3 个 JSONL fixture |
| M0-4 | `packages/protocol_replay` 回放引擎：读 fixture 回答请求（纯 Dart） | 1 个回放单测（`dart test`）通过 |
| M0-5 | 冻结本计划 + 记录 A7C 固件版本 | 计划签核 |
| M0-6 | 仓库就绪：`LICENSE`(Apache-2.0) + `NOTICE`、`.gitignore`、Flutter 工程骨架（`app/` + `packages/*` + `camera_platform`）、接入 `phonekit` | 首个 `feat:` 提交；`flutter analyze` / `dart test` 离线可跑 |

**验收**：回放引擎能完整「重放」一次握手；4 项验证有结论；仓库就绪（`LICENSE`/`NOTICE`/`.gitignore`/Flutter 工程骨架 + `phonekit` 接入）并有首个 `feat:` 提交。

### M1 · 协议核心（约 5 天）

| # | 任务 | 输出 |
|---|---|---|
| M1-1 | 包头 + 全部包类型编解码（含 UTF-16 名、GUID） | `packages/protocol` `packet/*`，单测 20+ |
| M1-2 | 事务层：请求/响应/数据三阶段、tid、超时、重试、取消 | `transaction/TransactionEngine` |
| M1-3 | 握手 + Probe 应答 + 事件通道 | `session/Handshake`、`event/EventChannel` |
| M1-4 | 初始化状态机（SDIO 三步 + GetExtDeviceInfo） | `session/CameraSession` |
| M1-5 | 属性数据集编解码（8B 头 + 记录）+ 属性表 + 能力探测 | `sdio/PropertyCodec`、`packages/device` `A7cProfile` |
| M1-6 | 配对：GUID 生成/持久化 + 首次配对引导流程（依 M0-1 结论） | `session/guid_store.dart` + `session/pairing.dart`（`PairingIdentity`/`Pairing`/`PairingGuidance`）；App 侧 `services/guid_store.dart` + `camera_platform` SharedPreferences |

**验收**：回放 fixture 上全流程通过；`dart test` 单测 ≥ 40 个；真机（Flutter debug 探测屏）能连上并打印设备信息 + 属性表 + 收到事件。

### M2 · Flutter 外壳与连接体验（约 4 天）

| # | 任务 | 说明 |
|---|---|---|
| M2-1 | 网络底座：`camera_platform` 提供 `requestNetwork` + `bindProcessToNetwork` + `NetworkCallback`、`MulticastLock`（SSDP 用 `RawDatagramSocket`） | 相机 AP 无外网时的关键 |
| M2-2 | 权限流：`INTERNET`、`NEARBY_WIFI_DEVICES`(33+)、`ACCESS_NETWORK_STATE`、通知(前台服务) | 拒绝后的降级（手动 IP） |
| M2-3 | 应用外壳与主题：接入 phonekit（`AppTheme`/`AppPalette`/`ThemeController`/`L10n`/`SurfaceCard` 等），注入中/英翻译表 | 复用 UI 基座 |
| M2-4 | 连接页：发现列表（fresh/已配对）、手动 IP、配对引导、错误与重试 | Flutter |
| M2-5 | 断线重连与状态恢复（回前台/切 Wi-Fi） | 退避策略 |
| M2-6 | 连接体验重设计（2026-12-31，决策 D32，方案见 `design/05-connection-experience-redesign.md`）：真一键探测（唯一相机热点自动 join → 链路就绪 → 握手）、密码记忆修复（输入即保存 / 旧键迁移 / 确证密码错自动重输 / 双键清除）、重抢退避收敛（1.5→3→6→12→24 s + `reacquire_exhausted`）、切网与回前台清残留、连接界面重排（折叠状态条 / 三横线菜单 / 圆角矩形上列 / 常显热点列表 / 统一长条连接键） | 已实现（离线全绿）；真机 7 条清单待用户验收 |

**验收**：连 A7C 自动发现并连上；断 Wi-Fi → 重连成功；飞行模式/拒绝权限有可读提示；M2-6 追加：点「连接」一次成功、输错密码自动重输、不点系统确认框后密码仍在、重启 App 密码仍在、菜单「忘记相机密码」生效、确认框不反复弹、启动默认收起。

### M3 · 取景与状态（约 3 天）

> 状态（2026-12-29）：**M3-1～M3-3 已实现**（离线全绿；真机已确认能显示取景画面，帧率 ≥10fps / 模式切换跟随 / 回前台不黑屏待相机充电后验收，决策 D26）。

| # | 任务 |
|---|---|
| M3-1 | LiveView：`GetObject 0xFFFFC002` 轮询（33ms 节流、丢帧策略、JPEG 帧经 `Image.memory` / `RawImage` 显示） |
| M3-2 | 状态栏：电量、存储介质/剩余张数、拍摄模式、当前参数值（属性↔UI 映射） |
| M3-3 | 性能：帧队列长度 1（只保留最新帧）、`RepaintBoundary`、避免主 isolate 卡顿 |

**验收**：取景稳定 ≥10fps；切换相机模式（M/A/S/P）UI 跟随；后台回来不黑屏。

### M4 · 拍摄与录像（约 5 天）

> 状态（2026-12-30）：**M4-1～M4-4 协议层与 App 层均已实现**（`packages/protocol/lib/src/capture/` + `app/lib/data/capture_controller.dart`、`app/lib/features/liveview/property_panel.dart`、取景页控件；离线全绿，决策 D27/D28）；真机验收待做。

| # | 任务 |
|---|---|
| M4-1 | 快门：S1(0xD2C1) Down/Up、S2(0xD2C2) 全按、`RequestOneShooting`；按下/释放时序与失败提示 |
| M4-2 | 录像：`MovieRecButton(0xD2C8)` 起停 + 事件确认（开始/停止状态、时长） |
| M4-3 | 参数面板：曝光三要素、ISO、EV、WB、对焦模式、AF 区域（读-改-写 + 范围校验，全部走能力探测） |
| M4-4 | PostView / `ShootingFileInfo(0xD215)`：拍完即时小图预览 |

**验收**：真实拍一张（手机看到快门释放 + 相机出片）；录像 10s 起停成功且事件状态一致；改 3 个参数在相机上确认生效。

### M5 · 卡内浏览与下载（智能控制会话，约 5 天）

| # | 任务 |
|---|---|
| M5-1 | `SetContentsTransferMode(ON)` 会话切换 + 5s 异步确认（`0xC20D`/`0xD295`） |
| M5-2 | 浏览：`GetStorageIDs → GetObjectHandles → GetObjectInfo`，分页 + Photo/Video 过滤（`EnumContentFilter`） |
| M5-3 | 缩略图网格（`GridView.builder` + 内存/磁盘缓存 + 占位/失败态），滚动不阻塞 |
| M5-4 | 下载队列：`GetPartialObject` 1MB 分片、`.part` 断点续传、进度、并发=1、前台 Service（`camera_platform`）、MediaStore 落盘 |
| M5-5 | 错误处理：空间不足、相机断开中断、权限不足（写 MediaStore） |

**验收**：浏览 100+ 项不崩；下载 JPEG 1 张 + 视频 1 段成功；中途杀 App 后重进能续传。

### M6 · 全量存取：PC Remote 与 USB（约 4 天）

| # | 任务 |
|---|---|
| M6-1 | `PcRemote` 会话：引导用户切相机菜单 → 连上后取最新一张（`0xFFFFC001`）、下 ARW |
| M6-2 | USB MTP：`camera_platform` 内用 `UsbManager` + `MtpDevice` 读卡内全部（ARW 原图），不做 USB 控制 |
| M6-3 | 删除：若 M0-3 通过则用 `DeleteObject(0x100B)`，否则从 UI 移除并在文档说明 |
| M6-4 | 模式切换向导：明确「现在能做什么/不能做什么」 |

**验收**：PC Remote 下下到 ARW；USB 插手机能浏览并拷出卡内旧 ARW；模式切换到回读一致。

### M7 · 打磨与发布（约 4 天）

| # | 任务 |
|---|---|
| M7-1 | 诊断包导出：设备描述 XML + 属性 dump + 会话日志（脱敏），一键分享（`share_plus`） |
| M7-2 | 错误文案：37 个响应码 → 可读中文；统一 `CameraError` |
| M7-3 | 设置：手动 IP、默认模式、缓存上限、清缓存 |
| M7-4 | i18n（中/英，phonekit `L10n`）、深浅色、无障碍（`Semantics`） |
| M7-5 | 文档与发布：README、LICENSE、NOTICE、CONTRIBUTING、issue 模板、v1.0.0 GitHub Release |

**验收**：v1.0.0 tag + 构建产物；新用户按 README 5 分钟连上；诊断包能脱敏导出。

### 排期（约 9 周，含等待用户实测的时间）

| 周 | 里程碑 | 周末真机 smoke |
|---|---|---|
| W1 | M0 | 4 项验证 + 抓包 |
| W2–3 | M1 | 连接 + 打印属性 |
| W4 | M2 | 自动发现 + 重连 |
| W5 | M3 | 取景 |
| W6 | M4 | 拍照 + 录像 |
| W7–8 | M5 | 浏览 + 下载 |
| W8–9 | M6 | ARW + USB |
| W9–10 | M7 | 发布 |

---

## 5. 测试计划

### 5.1 三层测试

| 层 | 内容 | 运行时机 |
|---|---|---|
| **L1 单元测试** | 包编解码、数据集编解码、状态机转换、属性映射、分片/续传算法（`packages/*`，`dart test`） | 每次提交（CI） |
| **L2 回放测试** | 用 M0 的 fixture 驱动 `CameraSession` 走完整流程（`packages/protocol_replay`，`dart test`）；每个新 opcode 都要有回放用例 | 每次提交（CI） |
| **L3 真机 smoke** | 用户按清单手测（见每里程碑验收） | 每个里程碑结束 |

**CI 门禁**：`dart test`（各 packages）+ `flutter analyze` + `flutter test` 全绿 + `dart format --output=none --set-exit-if-changed`；禁止 workflow 里跑真机。

### 5.2 真机 smoke 清单（固定模板，每里程碑复用）

1. 发现 → 连上 → 看设备信息
2. 取景出画面
3. 拍照成功（相机有「咔嚓」）
4. 录像 10s 起停
5. 参数改一项，相机屏幕确认
6. 浏览卡内 20 项
7. 下载 1 个文件并能在相册看
8. 断线重连一次

### 5.3 抓包与脱敏

- fixture 里不能有：相机序列号、MAC（`X_MacAddress`）、真实 GUID、文件路径里的用户名
- `tools/redact.py` 统一替换为 `00:00:00:00:00:00` / 固定占位 GUID
- 原始 pcap 不入库（`captures/` 进 `.gitignore`），只入库脱敏后的 JSONL
- fixture 字段定义与脱敏占位值：`devdocs/design/01-fixture-format.md`（D13）；工具用法：`tools/README.md`
- 回放引擎语义与匹配规则：`devdocs/design/02-replay-engine.md`（D14）；`Transport` 接口在 `packages/protocol`，回放实现 `ReplayCamera`/`ReplayTransport` 在 `packages/protocol_replay`
- 合成抓包（`tools/synth_capture.py`）用于离线自测与复现合成 fixture；与实测 fixture 用头记录 `synthetic` 区分

---

## 6. 风险登记表

| # | 风险 | 概率 | 影响 | 缓解 / 触发后的方案 |
|---|---|---|---|---|
| R1 | 第三方 App 无法让 A7C 完成首次配对（只认已配对的 GUID） | 中 | 高 | M0-1 前置验证；若不可行 → 不做「复用 IEM GUID」（不合法），改为 USB 优先 + 文档说明 Wi-Fi 仅限已配对设备；不是 V1 的致命伤 |
| R2 | 「智能控制」模式拿不到卡内枚举 / RAW | 中 | 高 | M0-2 前置验证；退路：V1 的「取旧图」走 USB MTP，Wi-Fi 只做遥控 + 最新一张 |
| R3 | 双模式互斥造成 UX 复杂、用户困惑 | 高 | 中 | 连接页用「能力卡片」明确列出当前模式能做什么；切换模式给向导 |
| R4 | Wi-Fi 1MB/s，下载体验差 | 确定 | 中 | 缩略图优先；队列 + 断点续传 + 速度显示；RAW 下载时提示建议 USB |
| R5 | 事件丢失 → UI 状态不同步 | 中 | 中 | 事件 + 定时属性刷新兜底（如 0xC203 后 GetExtDevicePropInfo 全量刷新） |
| R6 | Android 版本差异（13/14/15 的权限与本地网络限制） | 中 | 中 | 网络底座独立模块；每版真机验证；手动 IP 兜底 |
| R7 | 协议细节有误（静态分析未覆盖分支） | 中 | 中 | 每个 opcode 先有回放用例再写实现；抓包优先 |
| R8 | 单机型过拟合 | 确定 | 中 | `DeviceProfile` + 能力探测驱动 UI；诊断包收集社区机型数据 |
| R9 | 合规风险（代码被指搬运 IEM 反编译结果） | 低 | 高 | 只按 `PTP_IP_PROTOCOL.md` 的规格重写；不引入任何 smali/jadx 产物；NOTICE 写明 clean-room |
| R10 | 固件升级后行为变化 | 低 | 中 | 能力探测 + 版本记录在诊断包 |
| R11 | Flutter 后台执行受系统限制（前台 Service 下 Dart isolate 被回收/断连） | 中 | 中 | 下载分片小（1MB）+ offset 持久化，恢复后可续传；前台 Service 由 `camera_platform` 原生插件承载；必要时把下载循环下放原生侧 |
| R12 | phonekit 业务耦合 / 依赖偏重（geolocator、sensors_plus、image、archive） | 中 | 低 | 只使用其主题/widgets/l10n/权限基座；如包体或冲突成问题，拆出只含 UI 基座的子包 |

---

## 7. 工程约定

- **DoD**：代码 + 单测/回放用例 + 对应文档更新 +（涉及硬件行为时）真机确认。缺一不算完。
- **提交**：`feat(protocol): ...` / `fix(app): ...` 约定式提交；一个提交只做一件事。
- **分支**：`main` 保护，功能短分支合并；每个里程碑一个 tag（`v0.x`）。
- **版本**：`0.1.0`(M1) → `0.2.0`(M2) → `0.3.0`(M3–M4) → `0.4.0`(M5) → `0.5.0`(M6) → `1.0.0`(M7)。
- **目录**：`packages/` 放纯 Dart 协议与模型（`protocol` / `protocol_replay` / `device`）；`camera_platform/` 放 Android 系统胶水插件（Kotlin）；`app/` 放 Flutter 应用；`docs/` 放决策与能力文档（协议规格已迁出至 `G:\git\sony-camera-protocol`，见 `AGENTS.md` §7.3）；`devdocs/` 放本计划、`PROGRESS.md`、`design/`（不进用户文档站）。
- **依赖红线**：`packages/protocol` 零第三方依赖、不依赖 Flutter；`camera_platform` 不含协议逻辑；UI 复用 `phonekit`（path 依赖）只用于主题/widgets/l10n/权限基座。
- **日志**：结构化（tag 前缀，`dart:developer` `log` 封装），默认 INFO，debug 包可开 DEBUG；日志里不打印 GUID 全量、不打印文件路径。

---

## 8. 需要用户配合的点

| 时点 | 事项 |
|---|---|
| M0 之前 | 告知 A7C 固件版本；按清单做 4 项验证；按教程抓 3 组包（约 30 分钟） |
| 每个里程碑末 | 按「真机 smoke 清单」过一遍（约 10 分钟），回报异常 |
| M1 结束 | 确认 debug 探测屏能连上、属性表正确 |
| M7 | 装 v1.0.0 做一次完整走查 |

---

## 9. V2 展望（不在本计划内）

- 多机型：按社区诊断包补 `DeviceProfile`；接 CrSDK 覆盖新机型（作为独立 `CameraBackend` 实现）
- USB PTP 控制（`CameraBackend` 已留口）
- 蓝牙唤醒 / 位置信息写入
- 其它平台：纯 Dart 协议包可直接复用；Flutter 桌面端、iOS 均在可评估范围内（iOS 需另做平台胶水）

---

## 10. 与既有文档的对应

| 计划内容 | 依据文档 | 位置 |
|---|---|---|
| 路线选择 / 为什么 PTP/IP | `OPEN_SOURCE_APP_PLAN.md` §0 | `docs/OPEN_SOURCE_APP_PLAN.md` |
| A7C 能力边界 / 实测数字 | `A7C_CAPABILITY.md` | `docs/A7C_CAPABILITY.md` |
| UI 栈与协议层语言（方案 B） | `design/00-ui-stack-decision.md` | `devdocs/design/00-ui-stack-decision.md` |
| 握手、操作码、属性、事件、控制码 | `G:\git\sony-camera-protocol\docs\02..06-*.md`（重写整理自 `PTP_IP_PROTOCOL.md` §2–§9） | `G:\git\sony-camera-protocol\docs\`（外部原始参考仍在 `/home/edo/imedecode/docs/`，只读） |
| 枚举数值（1139 项） | `ptpip_enums.json` | 外部参考 `/home/edo/imedecode/` |
| 状态机 / 线程模型 / 数据流 | `CODE_DESIGN.md` §4、§9、§12 | 外部参考 `/home/edo/imedecode/docs/` |
| 代码规模参考（不需要那么大） | `CODE_MAP.md` | 外部参考 `/home/edo/imedecode/docs/` |

---

## 11. 现场攻坚计划（2026-12-30，不修订 M0–M7 冻结范围）

本节只记录**当前真机阻塞项**的收敛顺序，M0–M7 里程碑表保持不变。每项按 `AGENTS.md` §5/§7.2 留痕检索来源与核实状态；DoD 同为「代码 + 单测 + 文档 +（涉及硬件行为）标注待用户实机确认」。

### 11.1 检索来源与核实状态

| 来源 | 机型 / 核实状态 | 可借鉴 | 不可借鉴 |
|---|---|---|---|
| `imedecode` 官方反编译：`EnumFocusIndication`、`StillShootMode`、`S1ButtonOperation`/`S2ButtonOperation`、`cancelAutoFocus`、`SDIO_SetContentsTransferMode` | A7C，请求级事实已只读核对 | 合焦枚举 2/5/6、ActionDown 按住 S1→ActionUp 才 S2、`cancelAutoFocus`=释放 S1；`0x9212` 会让机身进入「正在导入影像」并禁用快门 | 源码/资源/注释不复制（clean-room 红线） |
| `SonyCompanion`：`SonyRemoteSession.pulseS1FocusLocked`、`PROTOCOLS_AND_HARDWARE.md` | 同类开源实现（A7C 系），思路与踩坑 | S1 后 220ms 起每 110ms 读 `0x9209`，命中合焦指示才抬 S1，上限 650ms；单线程 actor 串行 | 仅借思路，Kotlin 源码不引入 |
| `a7c-lut-studio`：`MainActivity.connectWifiInternal` / `onActivityResult` | 同类开源实现，思路与踩坑 | `Settings.ACTION_WIFI_ADD_NETWORKS` + `EXTRA_WIFI_NETWORK_LIST` 一次性登记系统网络；`onUnavailable` 区分密码/热点/取消授权 | 其主路径 `WifiNetworkSpecifier` 必然弹系统确认框，与本项目「无二次确认」要求冲突 |
| 本仓库 `devdocs/design/03-external-reference-notes.md`「针对已出现问题的定向检索」、`PROGRESS.md` §7 | 已核实结论 | Wi-Fi 无确认框路径在参考项目中**无现成答案**；tid 雪崩、`0x920C` 均未命中 | — |

### 11.2 任务顺序

| # | 任务 | 动作 | 验收 / DoD | 依赖 |
|---|---|---|---|---|
| **P0** | Wi-Fi「输入密码仍连不上」阻塞修复 | 见 §11.3：静默 suggestion 路径两次证伪后，用户明确要求恢复 `WifiNetworkSpecifier` 并接受系统确认框；主路径改为「已连直绑 → `enableNetwork` 复用已保存配置 → `WifiNetworkSpecifier` 精确请求 + `onAvailable` 绑定」，一次性系统入网引导仅保留为可选兜底 | 离线单测全绿；APK 装机；真机确认点热点输密码后系统弹框可连接相机（`current SSID` 变为相机热点、`bindProcessToNetwork` 生效）；`PROGRESS.md` 记录 `specifier=1` 诊断 | 无（最高优先） |
| **P1** | D31 快门：合焦门控替代盲等 | `shooting_controller.dart` 把 `halfPressHold=900ms` 改为 S1 期间轮询 `0xD213`（经 `0x9209` 属性读），命中 2/5/6 才发 S2，上限约 650ms；保留异常路径总释放 S1；S2 后诊断属性继续打印 | 协议层单测覆盖命中/超时/释放；APK 装机；真机连拍两张均出片（**待用户实机确认**） | P0（要能连上相机） |
| **P2** | 排查 `0x9212` 机身锁 | 真机复测前先看相机 LCD 有无「正在从连接的设备导入影像」；`diagnostics.dart` 的 `SDIO_SetContentsTransferMode` 只在 `runExperiments:true` 发，确认连接路径未误发 `mode=0` | 记录到 `G:\git\sony-camera-protocol` 对应功能域文档并标「来源 + 机型 + 核实状态」；若命中则补关闭流程 | P1 |
| **P3** | 诊断可观测性 | 荣耀 Android 12 会吞第三方 App 的 `Log.d`（本次 `CameraPlatform` tag 全 buffer 0 条），把关键状态（`savedEnabled`/`suggestionStatus`/`visible`/`current`）随 `joinOutcome` 回传 Dart，在探测日志/失败文案里可见 | 失败文案能直接区分「热点不可见」「系统未切换」「需一次性登记」 | P0 |
| **P4** | 真机回归 | 按 P0→P1→P2 顺序复测：连接 → 取景 → 连拍两张 → 参数/录像 | `PROGRESS.md` §7 流水 + `HANDOFF.md` 现场更新 | P0–P3 |

### 11.3 P0 诊断结论（真机取证，2026-12-30 17:20）

`adb shell dumpsys wifi` 显示：`current SSID(s): {iface=wlan0, ssid="he"}`；扫描结果含 `SSID: "DIRECT-auE1:ILCE-7C"` 但其 `ConnectAttempt: 0`；`WifiNetworkSuggestionsManager` 中 `dev.fiftyni.image` 的 suggestion 为旧 `DI1776D531`，`01:02:16` 新增 `configKey="DIRECT-auE1:ILCE-7C"WPA_PSK_dev.fiftyni.image--1--1`（说明 `refreshSuggestion` 已执行且用户密码已送达系统），但 `WifiClientModeImpl` 在 01:02 之后**没有任何 `CMD_START_CONNECT`**。因此不是密码错、也不是热点没开，而是**系统不愿从有互联网的家 Wi-Fi 切到无互联网热点**——`WifiNetworkSuggestion` 没有强制切换能力。这是 Android 12 的硬约束，参考项目 ALS/SC 用 `WifiNetworkSpecifier`（弹确认框）正是为此。

补充实测：`adb shell cmd package resolve-activity -a android.settings.WIFI_ADD_NETWORKS` 能解析到 `com.android.settings/.Settings$WifiAddActivity`，但 `exported=false`；`am start` 实测抛 `SecurityException: ... not exported from uid 1000`，App 在 `01:42:14` 触发同样被拒（`Permission Denial ... from uid 10244`），回退 `ACTION_WIFI_SETTINGS` 后用户仍未切到相机热点（`current SSID` 仍为 `he`）。

**用户决策（2026-12-30 17:44）**：「不行，还是连不上，你恢复 WifiNetworkSpecifier 试试」——即接受每次连接的系统确认框，换取能真正连上。按 `AGENTS.md` §5 步骤 2 检索到的可落地经验：SC `CameraConnectionController.requestWifiDirectNetwork`（`NetworkRequest.Builder().addTransportType(WIFI).removeCapability(INTERNET).setNetworkSpecifier(...)`、`withTimeoutOrNull(20s)`、`onAvailable` 保存并绑定 network）、ALS `releaseCameraWifi`（callback 必须保持注册，注销会释放请求并断开相机网络）、ALS `applyPreferredBand`（5GHz 优先严格匹配会失败，需能回退不限频段；A7C 热点在 2.4GHz 故直接不限频段）、本仓库 `HEAD` 原始 `requestCameraNetwork` 实现。不可借鉴：ALS 的 5GHz 强制与 `WifiConfiguration` 直连（Android 10+ 受限）。

### 11.4 P0 后续：连接成功但拍摄一直转圈（2026-12-30 18:18）

用户反馈「成功连接了，但点击拍摄一直在转圈」。真机取证（`screencap` 显示取景画面/参数栏正常、仅快门按钮 spinner；`dumpsys wifi` / `dumpsys connectivity` / `/proc/net/tcp`）：

- `02:16:27.234` App 注册 `NetworkRequest 2396`（`Specifier: WifiNetworkSpecifier ... SSID Match pattern=LITERAL: DIRECT-auE1:ILCE-7C`），`02:16:32.473 ACQUIRE for [198 WIFI]`、`02:16:32.295` 相机热点 `setNetworkSelectionStatus ... ENABLED`，用户点系统确认框后进入取景。
- `02:16:42.440` `setNetworkSelectionStatus: configKey="he"WPA_PSK ... ENABLED` —— **相机网络只存活约 10 秒就被系统切回家 Wi-Fi**；`dumpsys connectivity` 中 2396 仍在注册但 `activeRequest: null`。
- 当前 `current SSID(s): {iface=wlan0,ssid="he"}`、`wlan0=192.168.2.209/24`（家网段）、`/proc/net/tcp` 无 15740(0x3D7C) 连接，App uid 10244 仅剩本地监听。**PTP/IP socket 已不存在**，取景画面/参数栏均为断网前缓存。
- 断网后 `captureStill()` 的 S1/S2/释放/`refreshProperties`/PostView/备选 `RequestOneShooting` 各事务按 `CameraSession.timeout=5s` 逐个超时，累计可达约 1 分钟，故表现为「一直转圈」。荣耀 ROM 吞第三方 `Log.d` 与 `I/flutter`（`--pid=29994` 全 buffer 无业务日志），只能从系统侧取证。

根因：`ConnectivityManager.requestNetwork(request, callback, timeoutMs)` 的三参重载会由**框架在超时后释放请求**（即便 `onAvailable` 已触发），网络随即被系统拆除并回落到有互联网的 `he`；SC 用的是**无 timeout 重载** `cm.requestNetwork(request, callback)`，callback 常驻注册，正是 ALS `releaseCameraWifi` 注释所指的约束。核对来源：SC `CameraConnectionController.kt:593`（无 timeout 重载）、ALS `MainActivity.java:501`（`only5g ? 15000 : 40000` 三参重载，属其短时用法，不可借鉴）。

修复（P0 收尾，已完成）：native 改用无 timeout 重载 + 自管 `mainHandler.postDelayed` 加入超时（仅未 `onAvailable` 时注销 callback 并返回 `hotspot_missing`/`join_failed`），`onAvailable` 只 `cancelRequestTimeout()` 不注销 callback；`cancelRequestTimeout()` 新增。同时给 `CaptureController.captureStill()` 加可配置 `captureTimeout=30s` 总超时兜底与「拍摄超时：相机网络可能已断开，请重新连接相机 Wi-Fi 后重试」文案，避免链路再掉时无限转圈。回归 `protocol` 139/139、`app` 50/50（新增 1 条挂起序列测试）、`camera_platform` 11/11、analyze 无问题，APK 18:27 构建并覆盖安装。**待用户实机确认**：重新点热点输密码 → 系统确认框选连接 → 等待超过 1 分钟后确认 `current SSID` 仍是相机热点 → 点拍摄能出片/明确报错。确认后再进入 P1。



### 11.5 P0 再后续：框架约 2 分钟回收相机网络（2026-12-30 02:57）

用户「过一段时间掉了，提示取景失败，你截图看看」。截图：实时取景黑屏，中央 `取景失败：连接命令通道：SocketException: Connection timed out, host: 192.168.122.1, port: 15740`，参数栏全 `--`。真机时间线 `02:53:48.771` 注册 `NetworkRequest 2456` → `02:53:52.825` 连上相机热点 → `02:55:56.289` 系统切回 `he`（约 124 秒），当前 `current SSID: he`、无 15740 socket。§11.4 的无 timeout 重载修复有效（10s → 2min），但 `dumpsys wifi` 显示 `WifiNetworkFactory: mActiveSpecificNetworkRequest null` 而请求仍 `requested=true`，`mUserApprovedAccessPointMap` 保留 `dev.fiftyni.image=[AccessPoint: DIRECT-auE1:ILCE-7C, ...]`，即 ROM 回收无互联网 specifier 网络后回落到有互联网家 Wi-Fi；批准按 App+AP 持久，重复请求不应再弹框（ALS `releaseCameraWifi`「callback 常驻」经验仍适用，SC 无 timeout 重载仍为可借鉴来源）。

修复（已完成，代码 + 单测 + 文档）：native 在 `onLost` 后 1.5s 用同一已批准 specifier 静默重新 `requestNetwork`（最多 5 次），Dart `LiveViewController` 在取景轮询 fatal 后带退避自动 `reconnect()` 重建 PTP 会话。回归 `app` 51/51、`camera_platform` 11/11、analyze 无问题，APK 装机。**待用户实机确认**：2 分钟节点是否自动抢回并恢复取景（可短暂黑屏）、是否不再弹确认框。此项通过后才进入 P1（`0xD213` 合焦门控）。


### 11.6 分层保活与相机侧「不活跃关 Wi-Fi」（2026-12-31 03:19）

用户决策「1-4 都要执行」，并追问「相机本身有没有防止关闭 wifi 的功能？我看他不活跃一会就会关闭，我需要在 app 活跃时阻止这个」。按 `AGENTS.md` §5 步骤 2 检索结论已写入 `design/03-external-reference-notes.md`「相机侧『不活跃自动关闭 Wi-Fi』定向检索」。三方事实：官方 `EnumWiFiPowerOffEnableStatus`(0xD296) `DISABLE=0`/`ENABLE=1`，`WiFiOffCommandUtil.sendWifiOffCommand` 在 `!= ENABLE` 时 Toast「常時接続がONです。」并**拒绝发断电命令**，官方只读不写该属性（机身菜单项，可写性待实测）；SC `0xCC08 WIFI_ON` / `0xCC09 CAMERA_STATUS` 的 BLE 唤醒与 `idle polling 3.5s`；ALS 明确 **A7C 无 CC08/CC09**，BLE 唤醒不可用。故 App 侧可落地的是周期性 PTP 会话活动 + 读 0xD296 呈现状态，绝不发 `0xD2E8`。

| 层 | 措施 | 来源 / 核实状态 |
|---|---|---|
| 链路层 | ① `WifiLock`（`WIFI_MODE_FULL_LOW_LATENCY`，连上 acquire、解绑/引擎分离 release），补上原有的 MulticastLock | Android API，非参考项目结论 |
| 系统层 | ② 网络状态哨兵：4s 断言 `currentWifiSsid()`，**仅真掉线时** `scheduleReacquire()`；健康时绝不重发 `requestNetwork`（03:12:42 实测重复请求会再弹 `NetworkRequestDialogActivity`） | 用户「间隔 ping」直觉的合理内核；03:12 真机证伪「批准持久不再弹框」 |
| 兜底 | ③ 保留 `onLost` 重抢 + `LiveViewController` fatal 后带退避 `reconnect()` | §11.5 |
| 诊断 | ④ `detail` 加 `lease=<dhcpInfo.leaseDuration>` 与 `wifiLock=`；下次掉线看 `IpClient`/`DhcpClient` 续租日志，验证/排除 120s DHCP 租约假设 | 待实测 |
| **相机侧（新增）** | `LiveViewController.keepAliveInterval=3.5s` 周期性 `refreshProperties()`（`SDIO_GetAllExtDevicePropInfo`）+ 读 `0xD296` 暴露 `alwaysConnected`，OFF 时日志提示去机身菜单开启「常时连接」；**不写** 0xD296、**不发** 0xD2E8 | SC idle polling 3.5s / 官方取景流 / `WiFiOffCommandUtil`，A7C 相关均已核实 |

代码：`CameraPlatformPlugin.kt`（`acquireWifiLock`/`releaseWifiLock`/`startNetworkSentinel`/`stopNetworkSentinel`/`dhcpLeaseSeconds`，常量 `SENTINEL_INTERVAL_MS=4000`）、`app/lib/data/live_view_controller.dart`、`app/test/live_view_test.dart` 新增 keep-alive 测试。回归 `protocol` 139/139、`app` 52/52、`camera_platform` 11/11、analyze 无问题，APK 构建并装机无崩溃（dex 已校验 `acquireWifiLock`/`startNetworkSentinel`/`SENTINEL_INTERVAL_MS`）。**待用户实机确认**：连上后保持数分钟，看 2 分钟节点是否自动抢回、`lease` 值、相机 LCD 是否还提示连接结束；`alwaysConnected=false` 时按提示去机身菜单开启「常时连接」。确认后进入 P1。
