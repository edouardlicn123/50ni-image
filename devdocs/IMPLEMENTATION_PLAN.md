# 50ni-image · 实施计划（V1：A7C）

> 输入：`../docs/OPEN_SOURCE_APP_PLAN.md`（路线与拍板）、`../docs/A7C_CAPABILITY.md`（测试机能力边界）、
> 外部只读参考 `/home/edo/imedecode/docs/PTP_IP_PROTOCOL.md`（协议规格）、`/home/edo/imedecode/docs/CODE_DESIGN.md`（设计参考）、
> `/home/edo/imedecode/ptpip_enums.json`（枚举数值）。**这些外部报告不进本仓库**（clean-room 红线，见根目录 `AGENTS.md`）。
> 本文是**可执行计划**：范围、架构、里程碑、验收标准、风险、排期。
> 状态：待开工（M0 尚未开始）；进度实时状态见 `PROGRESS.md`。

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
| iOS / 桌面端 | V2 再评估（协议层是纯 Kotlin/JVM，为复用留了口） |
| USB PTP 控制 | V1 的 USB 只做 MTP 读卡；PTP-USB transport 留接口 |

### 1.3 前置约束（来自 A7C 实测，决定设计）

| 约束 | 设计含义 |
|---|---|
| 发现走 UPnP + HTTP 64321（`/dd.xml`、`/DigitalImagingDesc.xml`） | M2 要同时支持 SSDP 发现与手动 IP |
| PTP/IP over TCP 15740，命令/事件两条连接 | 传输层必须是双连接；事件通道独立协程 |
| `X_PTP_PairingNecessity=Necessary`，随机 GUID 被 `Init_Fail` 拒 | 配对是独立功能（M1），GUID 持久化；首次配对路径待 M0-1 确认 |
| 「智能控制」与「PC Remote」互斥；前者可浏览旧片(JPEG)，后者可 RAW 只能拿最新一张 | V1 就做**双模式**：`ControlMode` 抽象，两种会话；UI 明确提示当前能做什么 |
| Wi-Fi 实测 ≈0.95 MB/s | 浏览只加载缩略图；下载队列 + 进度 + 断点续传；下载 RAW 建议 USB |
| 相机 AP 无外网 | 必须 `requestNetwork` + `bindProcessToNetwork`（M2 的网络底座） |
| 协议为明文 TCP | 不做传输加密（协议本身如此），在 UI 注明 |

---

## 2. 技术选型

| 项 | 选择 | 理由 |
|---|---|---|
| 语言 / UI | Kotlin 2.x + Jetpack Compose（Material 3） | 单语言、声明式 UI |
| 异步 | 协程 + `Flow`/`SharedFlow` | 事件总线、状态流天然匹配 |
| 模块边界 | 多模块 Gradle：协议层是**纯 JVM 模块** | 可单测、可回放、可与 UI 解耦 |
| 序列化 | `kotlinx.serialization`（仅配置与诊断包） | 二进制协议手写编解码，不上库 |
| 网络 | 原生 `java.nio` / `Socket`（`TcpTransport`） | 协议是裸 TCP，HTTP 发现用 `HttpURLConnection` 即可 |
| 持久化 | `DataStore`（GUID、设置）；`MediaStore`（下载落盘） | 系统托管，免权限烦恼 |
| 后台 | 前台 Service（下载队列） | Android 14+ 需要 `dataSync` 类型 + 通知 |
| 图片 | `Coil`（缩略图） | Compose 原生 |
| 测试 | JUnit5 + 回放 fixture（JSONL，来自 pcap） | 无相机也能回归协议层 |
| 构建 | Gradle 8.x / AGP 8.x，`minSdk 26`，`targetSdk 35` | Android 8.0 起覆盖绝大多数 |
| 许可证 | Apache-2.0；`NOTICE` 声明与 Sony 无关 | 拍板 5 |

**依赖红线**：`core:protocol` 模块**零第三方依赖**（只用 Kotlin stdlib + JDK）。

---

## 3. 架构

### 3.1 模块划分

```
50ni-image/
├── AGENTS.md                 # 给 AI/协作者的工作约定与红线
├── README.md
├── docs/                     # 对外文档：决策记录、能力评估、脱敏后的协议规格（spec/，待补）
├── devdocs/                  # 开发内部文档：本计划、PROGRESS.md（进度）、设计笔记
├── protocol/                 # 纯 JVM（无 Android）：协议核心
│   ├── packet/               # 8B 包头编解码、全部包类型(1..14)
│   ├── transaction/          # Operation 请求/响应/数据三阶段、事务表、超时重试
│   ├── sdio/                 # 0x92xx 私有操作、属性数据集编解码、ControlDevice
│   ├── event/                # 事件通道解析（0xC2xx / 0x4000 段）
│   ├── session/              # 会话状态机（握手 → 初始化 → Ready → 断开）
│   └── model/                # 139 属性码/26 事件码/33 操作码/37 响应码的枚举与值对象
├── protocol-replay/          # 纯 JVM：把 pcap fixture 当“假相机”，供单测与离线调试
├── device/                   # 纯 JVM：DeviceProfile(A7cProfile) + 能力探测结果模型
├── data/                     # Android：CameraRepository、网络绑定、权限、DataStore、MediaStore
├── feature/
│   ├── connect/              # 发现列表 / 手动 IP / 配对引导 / 模式切换向导
│   ├── liveview/             # 取景 + 状态栏
│   ├── capture/              # 快门、录像、参数面板
│   └── gallery/              # 卡内浏览、缩略图网格、下载队列、本地已下载
├── app/                      # 装配、导航、主题、前台 Service、诊断包导出
├── tools/
│   ├── pcap2fixture.py       # pcap → JSONL fixture（离线）
│   └── redact.py             # 抓包脱敏（GUID / MAC / 序列号）
└── (docs/spec/ 待 M0 起从外部报告脱敏改写，见 §7 工程约定)
```

**依赖方向**：`app → feature → data → device → protocol`；`protocol` 不反向依赖任何模块；
`feature` 之间不互相依赖（通过 `data` 的 repository 通信）。

### 3.2 核心抽象（先定接口，再填实现）

| 抽象 | 职责 | 关键方法/状态 |
|---|---|---|
| `Transport` | 字节流通道（TCP 真机 / Replay 假相机） | `connect() / send(ByteArray) / receive(): ByteArray / close()` |
| `PtpIpCodec` | 包编解码 | `decode(header+body): Packet` / `encode(Packet): ByteArray` |
| `TransactionEngine` | 事务调度 | `submit(operation, params, data?): Result`（挂起函数，内部 tid/超时/重试） |
| `EventChannel` | 事件分发 | `events: Flow<CameraEvent>` + Probe 应答 |
| `CameraSession` | 会话状态机 | `State: Idle/Handshaking/Initializing/Ready/Failed` |
| `DeviceProfile` | 机型差异点 | `A7cProfile`: 初始化序列差异、分片步长 1MB、引导文案 |
| `Capability` | 能力探测结果 | `prop(code): PropCapability?`（值域、可写、当前值） |
| `CameraRepository` | 面向 UI 的单一入口 | `state: StateFlow<CameraState>`、`capture()`、`setProp()`、`browse()`、`download()` |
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

### 3.4 线程模型

- 1 个 `Dispatchers.IO` 读循环（命令连接）；1 个独立读循环（事件连接）
- 事务全部以 `suspend` 暴露；同一时刻仅允许 1 个在途事务（相机侧是串行的）
- 事件流 `SharedFlow(extraBufferCapacity=64)`；UI 用 `collectAsStateWithLifecycle`
- 下载队列单独串行（避免和事务抢带宽；A7C 的 1MB/s 经不起并发）

---

## 4. 里程碑

> 估算以「AI 编码 + 用户真机验证」的节奏给，每个里程碑结尾要用户做一次真机 smoke（清单随里程碑给）。

### M0 · 验证与回放底座（约 3 天）

| # | 任务 | 产出 |
|---|---|---|
| M0-1 | 用户执行 4 项实机验证（配对入口 / 卡内枚举 / DeleteObject / 录像键），记录结论 | `A7C_CAPABILITY.md` §5 回填 |
| M0-2 | 抓 3 组包：握手全序列、拍+录、下载（缩略图 + 原图） | `captures/*.pcapng`（脱敏后入库） |
| M0-3 | `pcap2fixture.py` + `redact.py` | 3 个 JSONL fixture |
| M0-4 | `protocol-replay` 回放引擎：读 fixture 回答请求 | 1 个回放单测通过 |
| M0-5 | 冻结本计划 + 记录 A7C 固件版本 | 计划签核 |
| M0-6 | 仓库就绪：`LICENSE`(Apache-2.0) + `NOTICE`、`.gitignore`、Gradle 工程骨架 | 首个 `feat:` 提交 |

**验收**：回放引擎能完整「重放」一次握手；4 项验证有结论；仓库就绪（`LICENSE`/`NOTICE`/`.gitignore`/Gradle 骨架）并有首个 `feat:` 提交。

### M1 · 协议核心（约 5 天）

| # | 任务 | 输出类 |
|---|---|---|
| M1-1 | 包头 + 全部包类型编解码（含 UTF-16 名、GUID） | `packet/*`，单测 20+ |
| M1-2 | 事务层：请求/响应/数据三阶段、tid、超时、重试、取消 | `transaction/TransactionEngine` |
| M1-3 | 握手 + Probe 应答 + 事件通道 | `session/Handshake`、`event/EventChannel` |
| M1-4 | 初始化状态机（SDIO 三步 + GetExtDeviceInfo） | `session/CameraSession` |
| M1-5 | 属性数据集编解码 + 139 属性表 + 能力探测 | `sdio/PropertyCodec`、`DeviceProfile` |
| M1-6 | 配对：GUID 生成/持久化 + 首次配对引导流程（依 M0-1 结论） | `session/Pairing` |

**验收**：回放 fixture 上全流程通过；单测 ≥ 40 个；真机（debug 探测屏）能连上并打印设备信息 + 属性表 + 收到事件。

### M2 · Android 外壳与连接体验（约 4 天）

| # | 任务 | 说明 |
|---|---|---|
| M2-1 | 网络底座：`requestNetwork` + `bindProcessToNetwork`、`MulticastLock`、SSDP | 相机 AP 无外网时的关键 |
| M2-2 | 权限流：`INTERNET`、`NEARBY_WIFI_DEVICES`(33+)、`ACCESS_NETWORK_STATE`、通知(前台服务) | 拒绝后的降级（手动 IP） |
| M2-3 | 连接页：发现列表（fresh/已配对）、手动 IP、配对引导、错误与重试 | Compose |
| M2-4 | 断线重连与状态恢复（回前台/切 Wi-Fi） | 退避策略 |

**验收**：连 A7C 自动发现并连上；断 Wi-Fi → 重连成功；飞行模式/拒绝权限有可读提示。

### M3 · 取景与状态（约 3 天）

| # | 任务 |
|---|---|
| M3-1 | LiveView：`GetObject 0xFFFFC002` 轮询（33ms 节流、丢帧策略、JPEG 解码显示） |
| M3-2 | 状态栏：电量、存储介质/剩余张数、拍摄模式、当前参数值（属性↔UI 映射） |
| M3-3 | 性能：帧队列长度 1（只保留最新帧），避免主线程卡顿 |

**验收**：取景稳定 ≥10fps；切换相机模式（M/A/S/P）UI 跟随；后台回来不黑屏。

### M4 · 拍摄与录像（约 5 天）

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
| M5-3 | 缩略图网格（Coil + 占位/失败态），滚动不阻塞 |
| M5-4 | 下载队列：`GetPartialObject` 1MB 分片、`.part` 断点续传、进度、并发=1、前台 Service、MediaStore 落盘 |
| M5-5 | 错误处理：空间不足、相机断开中断、权限不足（写 MediaStore） |

**验收**：浏览 100+ 项不崩；下载 JPEG 1 张 + 视频 1 段成功；中途杀 App 后重进能续传。

### M6 · 全量存取：PC Remote 与 USB（约 4 天）

| # | 任务 |
|---|---|
| M6-1 | `PcRemote` 会话：引导用户切相机菜单 → 连上后取最新一张（`0xFFFFC001`）、下 ARW |
| M6-2 | USB MTP：`UsbManager` + `MtpDevice` 读卡内全部（ARW 原图），不做 USB 控制 |
| M6-3 | 删除：若 M0-3 通过则用 `DeleteObject(0x100B)`，否则从 UI 移除并在文档说明 |
| M6-4 | 模式切换向导：明确「现在能做什么/不能做什么」 |

**验收**：PC Remote 下下到 ARW；USB 插手机能浏览并拷出卡内旧 ARW；模式切换到回读一致。

### M7 · 打磨与发布（约 4 天）

| # | 任务 |
|---|---|
| M7-1 | 诊断包导出：设备描述 XML + 属性 dump + 会话日志（脱敏），一键分享 |
| M7-2 | 错误文案：37 个响应码 → 可读中文；统一 `CameraError` |
| M7-3 | 设置：手动 IP、默认模式、缓存上限、清缓存 |
| M7-4 | i18n（中/英）、深浅色、无障碍（contentDescription） |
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
| **L1 单元测试** | 包编解码、数据集编解码、状态机转换、属性映射、分片/续传算法 | 每次提交（CI） |
| **L2 回放测试** | 用 M0 的 fixture 驱动 `CameraSession` 走完整流程；每个新 opcode 都要有回放用例 | 每次提交（CI） |
| **L3 真机 smoke** | 用户按清单手测（见每里程碑验收） | 每个里程碑结束 |

**CI 门禁**：`./gradlew test` 全绿 + detekt/ktlint + 禁止 workflow 里跑真机。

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

---

## 7. 工程约定

- **DoD**：代码 + 单测/回放用例 + 对应文档更新 +（涉及硬件行为时）真机确认。缺一不算完。
- **提交**：`feat(protocol): ...` / `fix(app): ...` 约定式提交；一个提交只做一件事。
- **分支**：`main` 保护，功能短分支合并；每个里程碑一个 tag（`v0.x`）。
- **版本**：`0.1.0`(M1) → `0.2.0`(M2) → `0.3.0`(M3–M4) → `0.4.0`(M5) → `0.5.0`(M6) → `1.0.0`(M7)。
- **目录**：`docs/spec/` 放对外规格（从外部报告脱敏改写，去掉 IEM 类名与内部细节，只留协议事实）；`docs/` 放决策与能力文档；`devdocs/` 放本计划、`PROGRESS.md`、设计笔记（不进用户文档站）。
- **日志**：结构化（tag 前缀），默认 INFO，debug 包可开 DEBUG；日志里不打印 GUID 全量、不打印文件路径。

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

- 多机型：按社区诊断包补 `DeviceProfile`；接 CrSDK 覆盖新机型
- USB PTP 控制（`Transport` 已留口）
- 蓝牙唤醒 / 位置信息写入
- 其它平台（协议层是纯 Kotlin，桌面 JVM 可复用）

---

## 10. 与既有文档的对应

| 计划内容 | 依据文档 | 位置 |
|---|---|---|
| 路由选择 / 为什么 PTP/IP | `OPEN_SOURCE_APP_PLAN.md` §0 | `docs/OPEN_SOURCE_APP_PLAN.md` |
| A7C 能力边界 / 实测数字 | `A7C_CAPABILITY.md` | `docs/A7C_CAPABILITY.md` |
| 握手、操作码、属性、事件、控制码 | `PTP_IP_PROTOCOL.md` §2–§9 | 外部参考 `/home/edo/imedecode/docs/`（待脱敏改写进 `docs/spec/`） |
| 枚举数值（1139 项） | `ptpip_enums.json` | 外部参考 `/home/edo/imedecode/` |
| 状态机 / 线程模型 / 数据流 | `CODE_DESIGN.md` §4、§9、§12 | 外部参考 `/home/edo/imedecode/docs/` |
| 代码规模参考（不需要那么大） | `CODE_MAP.md` | 外部参考 `/home/edo/imedecode/docs/` |
