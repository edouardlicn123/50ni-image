# 50ni-image · 立项准备清单

> **架构口径更新（2026-12-28，D11）**：立项时技术栈定为 Kotlin + Compose、协议层纯 JVM；开工前已改选 **Flutter UI + 纯 Dart 协议层（方案 B）**，见 `../devdocs/design/00-ui-stack-decision.md` 与 `../devdocs/IMPLEMENTATION_PLAN.md`。本文其余部分保留为立项时的决策记录（`§2.C` 的技术栈与目录草案为历史内容）。

> 目标：基于对官方 App 协议行为的分析经验，从零实现一个开源 App：
> 连接相机 → 浏览/存取图片 → 控制视频拍摄。
> 本文只回答一件事：**开工前必须准备什么，以及先走哪条路。**
>
> 已拍板后的可执行实施计划见 `../devdocs/IMPLEMENTATION_PLAN.md`（模块、里程碑、验收、风险、排期）；
> A7C 单机能力边界见 `A7C_CAPABILITY.md`；进度跟踪见 `../devdocs/PROGRESS.md`。
> 文中提到的 `PTP_IP_PROTOCOL.md`、`ptpip_enums.json`、`CODE_DESIGN.md`、`CODE_MAP.md` 等**未入库**，
> 位于项目外部的只读参考目录（路径见 `AGENTS.md` §7；clean-room 红线见根目录 `AGENTS.md`）。

---

## 0. 先做一次路线选择（最重要，决定后面全部工作）

官方 App 里同时存在多套控制栈，它们在**是否依赖索尼签名**上完全不同。这直接决定了「能不能做成开源」。

| 路线 | 传输 | 是否需要索尼密钥/签名 | 开源可行性 | 机型覆盖 |
|---|---|---|---|---|
| **A. PTP/IP + Sony SDIO 扩展** | TCP 15740（双连接） | **不需要**，纯协议 | ✅ 可以完全自研、合法开源 | 支持 PTP/IP 的一代机型（dd.xml 功能列表命中 `PtpIpRemoteShooting`/`PtpIpRemoteControl`） |
| **B. 旧版 Camera Remote API** | HTTP JSON-RPC，`/sony/camera` | 不需要 | ✅ 可以，但已废弃 | 2019 前老机型 |
| **C. 官方 Camera Remote SDK（CrSDK）** | 索尼闭源库 | 需向索尼申请 Developer 身份 | ⚠️ 可开源外壳，SDK 受许可约束 | 新机型（a7 IV / a7S III / FX3 等）覆盖最全 |
| **D. 新版 Scalar WebAPI（复用官方 App 的签名鉴权）** | HTTP JSON-RPC + 签名鉴权 | **需要官方 App 自己的 APK 签名证书作为输入** | ❌ 开源分发既不可能也不合法 | — |

**结论：第一版走 A（PTP/IP）。** 理由：

- 唯一「零授权依赖 + 协议已完整还原」的路径：`PTP_IP_PROTOCOL.md`（33 操作码 / 37 响应码 / 26 事件码 / 139 设备属性 / 31 控制码 / 35 按钮）+ `ptpip_enums.json`（1139 项数值）已经能直接当规格书用；
- 官方 App 的录像控制（`MovieRecButton`）、按键（`S1`/`S2`）、LiveView、PostView 分片下载全部在这条栈上；
- 路线 B 在现行官方 App 中已无入口（不再引用 `/sony/camera` 或 remote 服务），说明官方已下线，不必再投；
- 路线 D 的鉴权输入是 **官方 App 的签名证书字节**，算法虽可分析，但开源 App 不可能携带官方证书 —— 这是硬墙，不是难点。

> 只有当「目标机型不在 PTP/IP 支持范围内」时，才需要叠加路线 C。

---

## 1. 必须先回答的 5 个问题（决策前置）

| # | 问题 | 为什么卡住后面 |
|---|---|---|
| 1 | **目标机型白名单**（3~5 台，含固件版本） | 决定走 A 还是 A+C；同一操作在不同机型上支持差异极大（能力矩阵） |
| 2 | **首个交付平台** | 建议先做「协议库 + CLI」，UI 后置；Android 的 Wi-Fi 直连是独立的大坑（见 §2.B） |
| 3 | **「存取图片」的边界** | 只下 JPEG 缩略图？还是 ARW/RAW 原图、视频文件、删除、上传？——决定要不要实现 `GetObject` 分片与 MTP 层 |
| 4 | **「控制视频拍摄」的边界** | 只开始/停止录像？还是要改曝光、对焦、白平衡、码率、实时预览？——决定要覆盖多少 `0xD2xx` 属性 |
| 5 | **许可证** | 自研 Apache-2.0 最省事；若要链接 libgphoto2 则 LGPL-2.1 动态链接 + 声明 |

---

## 2. 准备清单

### A. 资料与协议（已完成约八成，还缺三样）

已具备，可直接当规格用：

- `PTP_IP_PROTOCOL.md` — 381 行完整协议规格（握手时序、双连接、分片、LiveView 两条路径、拍照链路）
- `ptpip_enums.json` — 76 枚举 / 1139 项精确数值
- `CODE_DESIGN.md` — 分层、状态机、线程模型、11 种设计模式、3 条端到端数据流
- `CODE_MAP.md` — 40 个子包职责 + 「按问题找代码」索引

还缺（开工前要补）：

1. **真机抓包（P0，唯一阻塞项）**——目前所有结论都来自静态分析，没有一条经过线上验证。至少抓三组：
   - 连接握手全过程（`InitCommandRequest` → `InitCommandAck` → `InitEventRequest` → `OpenSession` → `SDIO_Connect[1,2,3]` → `GetExtDeviceInfo`）
   - 录像开始/停止（看 `MovieRecButton` 对应的控制码实际下发的 `Down/Up` 时序，以及事件里的录制状态）
   - 一张照片的 `GetObjectInfo` + `GetPartialObject` 全流程（验证 512KB 分片与 `0xFFFFC001` 缩略图）
2. **机型能力矩阵**——把「机型 × 支持的操作/属性」列成表；实现上不要硬编码，要做**能力探测**：读 `GetExtDeviceInfo` 拿到的 139 项属性，按属性是否存在/取值判断能力边界
3. **错误码 → 用户文案映射**——37 个响应码目前只有数值，产品层面要能翻译成人话（「相机正忙」「存储卡未插入」）

外部可参考的公开实现（**只读思路，不要拷贝代码**）：
- `libgphoto2` 的 PTP/IP 与 Sony SDIO 部分（LGPL，可作为「另一个独立实现」交叉验证我们的协议理解）
- `Sony Camera Remote API`（旧版 `/sony/camera` 的 Python 封装，用于路线 B 求证）
- `exiftool` 的 Sony MakerNotes 标签表（下载原图后读元数据）

### B. 真机与网络环境（Android 上最大的坑在这里）

- **至少 3 台不同代际的相机** + 一台固定固件版本（固件差异比机型差异更容易踩）
- **抓包方案**：相机开 AP 模式时手机直接连它，手机上抓不到自己的流量。可行做法两种：
  - 笔记本开热点 → 相机连笔记本的 AP → 笔记本网桥抓包（推荐，不改相机）
  - 一个 OpenWRT/树莓派做 AP 中继，`tcpdump` 落 pcap
- **Android 的网络绑定**（这是「能跑通」和「看起来能跑」的分界线）：
  - 相机 AP 没有互联网，系统默认会把流量走蜂窝 → 必须 `ConnectivityManager.requestNetwork()` 拿到 `Network` 并 `bindProcessToNetwork()` / `Network.bindSocket()`
  - Android 13+ 需要 `NEARBY_WIFI_DEVICES`；Android 14+ 本地网络访问有新限制
  - 部分机型 Wi-Fi 直连时系统会弹「此网络无法访问互联网，是否保持连接」，需要 `NetworkCallback` 处理
- 发现阶段需要 `MulticastLock`（SSDP 组播 `239.255.255.250:1900` 在 Android 上默认被过滤）
- 备用方案：手动输入相机 IP（跳过 SSDP），调试期非常有用

### C. 工程准备

**仓库结构（建议）**——协议层与 UI 彻底分离，保证协议库可单测、可被 CLI 复用：

> 注：以下为立项时的结构草案；最终以 `../devdocs/IMPLEMENTATION_PLAN.md` §3.1 为准。

```
50ni-image/
  protocol/        # 纯 Kotlin/JVM，无 Android 依赖
    transport/     # TcpChannel、双连接管理、超时/重试
    packet/        # 8 字节包头编解码、各 packet 类型
    transaction/   # OperationCode/ResponseCode、事务 ID、分片重组
    sdio/          # 私有扩展：ControlDevice / 属性读写 / 按钮
    model/         # 139 个设备属性、26 个事件的类型化模型
  device/          # 会话状态机：握手 → OpenSession → SDIO_Connect → 就绪
  media/           # 浏览（对象句柄/容器）、缩略图、原图分片下载、PostView
  cli/             # 命令行 PoC（第一阶段交付物）
  app/             # Android UI（后置）
  docs/            # 规格（可由现有 4 份报告脱敏改写）
  testdata/        # 抓包回放：pcap → 解析断言
```

**技术栈**：
- Kotlin 2.x + 协程/`Flow`（事件总线天然适合 `SharedFlow`）+ `kotlinx.serialization`
- 协议层零第三方依赖；Android UI 用 Compose + Coil（缩略图网格）
- 若引入 libgphoto2：NDK + 动态 `.so`，注意 LGPL 的「可替换」要求

**测试策略（决定项目能不能长期维护）**：
- 抓包回放测试：把真机 pcap 切成「请求/响应」二元组，喂给协议层做纯单测，**不依赖相机**
- 真机矩阵手测：由人执行（保持本项目「AI 不改设备、不跑实机」的约定）
- 每次改协议层，先跑回放测试，再上真机

**CI**：`./gradlew test`（回放测试必须全绿）+ detekt/ktlint；真机用例不进门禁。

### D. 合规与法务（决定能不能公开）

1. **Clean-room**：分析得到的**文档/数值表**可以作为规格（事实性数据），但**不要把任何反编译产物或补丁搬进开源仓库**。实现只依据「规格 + 公开协议」重写。
2. **不使用索尼的任何资产**：商标、图标、`DeveloperID`、`libpmmtp.so`、鉴权常量、官方 App 的签名证书 —— 全都不能进仓库。特别是依赖官方证书的鉴权：它的输入来自官方 App 自己的证书，任何开源分发都等于分发别人的私钥材料，法律上直接踩线。
3. **不做绕过限制的功能**：不改固件、不绕过配对/授权、不伪造设备身份。只做「用户对自己拥有设备的合法控制」。
4. 若用 `libgphoto2`：LGPL-2.1，动态链接 + 保留声明 + 允许用户替换库版本。
5. 若用 CrSDK：走官方申请，遵守其许可（不得单独再分发 SDK）。
6. 仓库加 `NOTICE` 说明「本项目与 Sony 无关，未使用索尼任何代码或资产」，README 里写清支持机型是「实测支持」而非「官方兼容」。

---

## 3. 第一版 MVP 的范围（建议收敛到这里）

按依赖顺序排，前一档不通不做后一档：

**M1 · 连上**
- SSDP 发现 → 取 `LOCATION` → 解析 dd.xml → 判定 PTP/IP 能力
- `InitCommandRequest/Ack` → `InitEventRequest` → `OpenSession`（或 Sony 的 `SDIO_OpenSession`）
- `SDIO_Connect[1,2,3]` → `GetExtDeviceInfo` → 打印 139 项属性
- 事件长连接 + 断线重连 + 超时

**M2 · 看见**
- LiveView：两条路径任选其一（`GetObject(0x1009)[0xFFFFC002]` 33ms 节流最省事，先跑通；HTTP 流后续再优化帧率）
- 缩略图列表：`GetObjectInfo` + `GetPartialObject` 取 `0xFFFFC001` 的 512KB 分片

**M3 · 拍下来**
- 静帧：`S1`（`0xD2C1`）Down → Up，或 `RequestOneShooting`
- 事件里收 `ShootingFileInfo(0xD215)` → PostView 取预览
- 原图：`GetObjectInfo` + `GetPartialObject` 512KB 分片落盘 → 写 MediaStore / SAF

**M4 · 录下来**
- `MovieRecButton`（`EnumControlCode.MovieRecButton`）按下 → 事件里轮询录制状态 → 再按停止
- 录完的文件走 M3 的下载链路

**M5 · 能用**
- 能力探测 UI（哪些按钮灰掉）
- 错误码文案、重连、进度
- 设置：改曝光/对焦（先做 2~3 个 `0xD2xx` 属性验证通道，再铺开）

> `CODE_DESIGN.md` 里已经画好了这三条端到端数据流（WebAPI 拍照 / PTP/IP 拍照 / 三种下载路径），M1–M4 就是把其中 PTP/IP 那两条落地。

---

## 4. 提前要挖的坑（按踩中概率排序）

1. **双连接**：15740 上命令连接与事件连接是**两条独立 TCP**，事件连接要单独线程/协程，且必须在 `OpenSession` 之后立刻建立，否则相机不发事件
2. **分片**：`GetPartialObject` 每片 512KB，大文件要多次往返；`FreeObjectHandle` 忘了会泄漏句柄，连续下载几十张后相机拒绝服务
3. **Android 走蜂窝**：不 `bindProcessToNetwork` 的话请求会超时，且报错非常隐蔽（看起来像相机没响应）
4. **SSDP 组播**：不拿 `MulticastLock` 收不到 `LOCATION`
5. **必须先开「远程拍摄模式」**：部分机型要先通过 `SetExtDevicePropValue` 把某个 `0xD2xx` 属性置为 remote，才接受 `ControlDevice`——已知流程里就有这一步，MVP 要留出这个钩子
6. **事件轮询兜底**：事件连接可能静默，需要用 `GetEvent` 定时拉一次对齐状态
7. **固件差异**：同一机型升级固件后属性码可能变；用能力探测而不是硬编码 if-else
8. **资源未解析**：分析时未解析 APK 资源，机型兼容清单可能在资源数组里；如果发现某些机型行为对不上，再去 APK 里翻资源补一次

---

## 5. 建议的推进节奏

| 阶段 | 内容 | 出口标准 |
|---|---|---|
| W1 | 真机抓包 3 组 + 回放测试框架 | pcap 能切成用例、协议层能解析 |
| W2–3 | M1 连上（协议层 + CLI） | CLI 能打印 139 项属性、能收到事件 |
| W4 | M2 看见 | CLI 能流式出 LiveView 帧、能下缩略图 |
| W5 | M3 拍下来 | CLI 能拍一张并落盘完整 JPEG/ARW |
| W6 | M4 录下来 | CLI 能起停录像并拿到文件 |
| W7–8 | M5 + Android 壳 | 手机上连相机、点快门、看预览、下载 |

每阶段结束做一次「换个机型还能不能跑」的回归——这是开源项目兼容性的唯一保障。

---

## 6. 已拍板（2026-12-28 更新，原「待拍板」清单）

| # | 决策 | 结论 | 对计划的影响 |
|---|---|---|---|
| 1 | 目标机型 | **仅 ILCE-7C（A7C）一台** | 只做单机型验证；兼容性靠能力探测；详见 `A7C_CAPABILITY.md` |
| 2 | 首个形态 | **直接上 Android App** | 必须同步做协议层 + 回放测试（否则没法在单机上迭代）；不单独出 CLI |
| 3 | 图片存取 | **全部** | 但 A7C 上「上传」不可行、「RAW / 旧片浏览」需双模式切换、「删除」待验证 → 见 `A7C_CAPABILITY.md` §3 |
| 4 | 视频控制 | **全部**（起停 + 曝光/对焦 + 高级参数） | 属性写入通道（`0xD2xx`）要一次做全，UI 由能力探测驱动 |
| 5 | 许可证 | **Apache-2.0**（自研，不链 libgphoto2） | 协议层零外部依赖，clean-room 重写 |
| 6 | CrSDK 补充 | **接受**（后续接新机型再用） | 先不引入；封装成可替换的 `Transport/Backend` 接口留口 |

**A7C 关键实测事实**（第三方 2026-11 抓包 + 参考实现互证）：
- 发现 = UPnP/SSDP + HTTP **64321**（`/dd.xml`、`/DigitalImagingDesc.xml`，`X_PTP_Versions=3.00`、`X_PTP_PairingNecessity=Necessary`）
- 控制 = TCP **15740** 双连接，握手后 `0x9201 SDIOConnect[1/2/3]` + `0x1001` + `0x9202` + `0x9209` 初始化
- 取景 `0xFFFFC002` 轮询；新拍 `0xFFFFC001`；`GetPartialObject` 每步 1 MB（参考实现 512KB）；实测 **≈0.95 MB/s**
- **必须先验证配对**：随机 GUID 会被 `Init_Fail` 拒，相机只认已记住的 GUID（M0 清单见 `A7C_CAPABILITY.md` §5）
- 「智能控制」与「PC Remote」互斥：智能控制可浏览旧片（JPEG）；PC Remote 可拿 RAW 但只能拿最新一张；USB MTP 可读全卡

---

