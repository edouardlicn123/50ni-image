# A7C（ILCE-7C）能力评估 —— 唯一测试机能提供什么

> 结论先行：A7C 走 **Wi-Fi PTP/IP（TCP 15740）** 这套栈，和本项目主路线一致，能覆盖「遥控拍摄 + 录像 + 取景 + 卡内浏览/下载」的绝大部分。
> 但有 3 条硬边界：**Wi-Fi 实测约 1 MB/s**、**RAW 只在 PC Remote 模式/ USB 下拿得到**、**「使用智能手机控制」与「PC Remote」两个模式互斥**。
> 另外配对要求随固件/状态而变：参考机 2.02 为 `Necessary`（GUID 绑定），**用户本机 2.03 设备描述为 `Unnecessary`**（2026-12-29 实测），随机 GUID 直接通过握手（M1 探测屏实测，见 §5）。

---

## 1. 实测确认的协议事实

来源：第三方 2026-11 对 A7C（参考机固件 2.02）的 Wi-Fi 抓包（PTP/IP over AP）；用户本机：ILCE-7C 固件 **2.03**（2026-12-29 手机直连相机 AP 实测，见下）。

### 1.1 发现（UPnP/SSDP + HTTP **64321**）

```
GET /dd.xml                  → <friendlyName>ILCE-7C</friendlyName>
                               <serviceType>urn:schemas-sony-com:service:DigitalImaging:1</serviceType>
                               <controlURL>/upnp/control/DigitalImaging</controlURL>
GET /DigitalImagingDesc.xml  → <X_ModelName>ILCE-7C</X_ModelName>
                               <X_FirmwareVersion>2.02</X_FirmwareVersion>
                               <X_Category>ILCE</X_Category>
                               <X_ServerType>Control with Smartphone</X_ServerType>
                               <X_MacAddress>…</X_MacAddress>
                               <X_PTP_Versions>3.00</X_PTP_Versions>
                               <X_PTP_PairingNecessity>Necessary</X_PTP_PairingNecessity>
```

- 用户本机 2026-12-29 实测（固件 2.03，手机直连相机 AP）：`http://192.168.122.1:64321/DigitalImagingDesc.xml` 返回 `X_FirmwareVersion=2.03`、`X_ServerType=Control with Smartphone`、`X_PTP_Versions=3.00`、`X_PTP_PairingNecessity=Unnecessary`；`15740/tcp` 可建立 TCP 连接；`dd.xml` 含 `X_ScalarWebAPI_LiveView_URL`（本次端口 60152）。
- 没有 `X_SSH_Support` 字段，全流程 0 个 22 端口连接 → **A7C 不需要 SSH/libssh2**（该特性只属于别的机型）。
- 端口 64321 与 `DigitalImaging` 服务是该机型的 UPnP 发现入口，`X_PTP_Versions` 非空即走 PTP/IP 遥控路径。

### 1.2 握手与索尼初始化（TCP 15740）

```
C→H  Init_Command_Request (GUID + friendlyName)
H→C  Init_Command_Ack     (connectionNumber + 相机 GUID + "ILCE-7C")
C→H  OpenSession(1)
C→H  0x9201 SDIOConnect  params=[1,0,0]
C→H  0x9201 SDIOConnect  params=[2,0,0]
C→H  0x1001 GetDeviceInfo          → 303 字节
C→H  0x9202 GetExtDeviceInfo       → 260 字节
C→H  0x9201 SDIOConnect  params=[3,0,0]
C→H  0x9202 GetExtDeviceInfo       → 260 字节
C→H  0x9209 SetDevicePropValueEx   → 3,206 字节 blob
C→H  0x920E / 0x9205 …             → 读属性
```

**配对（GUID 绑定）**：参考机 2.02 为 `X_PTP_PairingNecessity=Necessary`，实测随机 GUID 会被拒（`Init_Fail type=5 reason=1`，连试 6 次全拒），换用相机已记住的 GUID 立刻 ACK。→ 相机按 GUID 记忆配对方，不认识的 GUID 会被拒绝。
→ **用户本机 2.03 实测（2026-12-29，本项目 App 探测屏）**：设备描述为 `Unnecessary`；用**随机 GUID** 发 `InitCommandRequest` 直接收到 `InitCommandAck`（相机名 `ILCE-7C`、`connectionNumber` 每次随机），相机屏幕无需任何确认，**首次连接不需要官方 App 配对**。→ R1 在 2.03 上解除；旧固件/参考机 2.02 的 `Necessary` 行为保留在文档中，客户端仍须处理 `InitFail` 并提示配对。
→ **客户端约定（M1-6）**：首次生成并持久化随机 GUID，重连与重启复用；`InitFail` 时保持同一 GUID 并给出配对引导（`session/pairing.dart`），仅用户主动重置时换 GUID。

**握手全序列（用户本机 2.03 实测，2026-12-29）**：`InitCommandRequest` → `InitCommandAck` → 事件通道 `InitEventRequest` → `InitEventAck` → `OpenSession(1)` → `SDIO_Connect(1,0,0)` → `SDIO_Connect(2,0,0)` → `SDIO_GetExtDeviceInfo(300)` → `SDIO_Connect(3,0,0)`，每个 SDIO 步骤响应均为 `0x2001 OK` 且带 DataIn（Connect 1/2/3 各 8 字节，`GetExtDeviceInfo` 260 字节）。**若跳过 `GetExtDeviceInfo(300)` 直接发 `SDIO_Connect(3,0,0)`，相机会返回 `0xA101`** —— 该私有码的语义即「连接阶段顺序不满足」。
- 初始化后 `GetDeviceInfo (0x1001)` 实测 303 字节：`manufacturer=Sony Corporation`、`model=ILCE-7C`、`deviceVersion=2.03`、31 项操作、15 项事件、标准 `devicePropertiesSupported` 为 0（属性全部走 SDIO 扩展 `0x9209`）。31 个操作码的完整列表尚未入库核对（探测屏/连接页未 dump 明细）；**是否含 `0x923B`–`0x923E`（RemoteTransfer）待用户确认**（见 `REFERENCE_PROJECTS.md` §5）。`SDIO_GetExtDeviceInfo(300)` 的 DataIn 实测 260 字节（另一次连接为 258 字节）。
- `SDIO_GetAllExtDevicePropInfo(0x9209, [0])` 实测带 **8 字节头**（`u32 recordCount` + `u32 reserved=0`）+ 变长属性记录（不是参考枚举的 139 项）。**属性项数随相机状态动态变化**：2026-12-29 M1 收尾实测 3626 字节 / **97 项（可写 31）**，同日 M2 连接实测 3105 字节 / **96 项（可写 30）**，诊断实验进入内容传输模式后增量刷新亦累计 96 项（较 97 少 1）。因此**客户端必须以 8 字节头的 `recordCount` 为准，不得写死项数或可写数**。两次 dump 中 `GetSet=1` 约 48 项、`FormFlag` 只出现 `0/1/2`（None/Range/Enumeration），有 16 个属性码不在参考表内（`0xD268`、`0xD269`、`0xD26B`–`0xD270`、`0xD279`–`0xD280`），客户端显示 `Unknown(0x....)`。关键实测值：LiveView Status=`1`、LiveView URL=`http://192.168.122.1:<port>/liveviewstream?...`、Movie Recording State=`0`（DispOnly）、Still Capture Mode=`1`、ISO=`16777215`（尚未设值/自动）、F-Number=`280`、Battery Level=`6`、Battery Remaining=`69`。97 项那次真机 dump（LiveView URL 查询串脱敏）存 `packages/protocol/test/fixtures/a7c_2.03_properties.bin` 作 golden fixture。
→ **第三方 App 首次如何让 A7C 记住自己的 GUID，是 M0 第一件要验证的事**（见 §5）。

### 1.3 取景、取图

| 项 | 句柄/操作 | 备注 |
|---|---|---|
| LiveView | `GetObject` 轮询 `0xFFFFC002` | 实测 1617 次轮询一次会话；参考实现约 33ms 节流 |
| 最新一张（新拍） | `0xFFFFC001` | 「最后一张」，内容随拍摄变化 |
| 取文件 | `GetPartialObject`(0x101B) | **客户端每次 1 MB 步进**（第三方抓包实测）；常见实现为 512KB 分片。offset 入参，天然支持断点续传 |
| 文件大小 | ARW 压缩 ≈23.6 MB / 未压缩 ≈48–50 MB；JPEG ≈0.6–0.9 MB | 文件名 `DSC0xxxx.ARW/.JPG` |
| 速度 | 实测 143 MB / 150 s ≈ **0.95 MB/s**（含取景并发） | Wi-Fi 上限就在这，想快只能走 USB |
| 事件 | 独立第二条 TCP | 必须开，否则只能轮询 |

### 1.4 内容传输相关细节

- 卡内浏览过滤：`All / Photo / Video` 三类
- A7C 这条 PTP/MTP 传输链上没有删除能力；删除只出现在新机型的 WebAPI 能力中
- 不提供「上传到相机」入口 → **上传在 A7C 上不可行**
- 浏览卡内前需先 `SetContentsTransferMode(ON)`，成功后才可枚举
- **参考项目提示的待核实项**（详见 [REFERENCE_PROJECTS.md](REFERENCE_PROJECTS.md)）：
  - 新机型支持非阻塞 `RemoteTransfer`（`0x923B`–`0x923E`），不发 `0x9212`、相机保持可拍摄；A7C 是否支持待核对 `GetDeviceInfo` 的操作码列表。
  - A7C 2.03 的 DLNA 64321 只读通道（需相机处于「发送到智能手机/手机浏览」模式）可浏览/下载 JPG 与视频，但 `ORG_*.ARW` 未装模组时返回 404；作为备选，不替代 PTP。
  - A7C 原厂 BLE `8000CC00` 无 `0xCC08` 等新机型特征，纯客户端无法通过 BLE 唤起热点（需用户在相机上手动开启对应模式）。
  - 第三方 SevenSee（`ProductivityToys/sevensee`，固件 2.00）走的是「USB 服务模式安装机内服务 + 配套 App」路线（闭源、仅公开文档）；其功能与速度自述均依赖机内服务，本项目纯客户端路线不采用，只作产品参考（见 `REFERENCE_PROJECTS.md` §4）。

---

## 2. 三种会话模式（互斥，决定能做什么）

A7C 的 Wi-Fi 控制分两个互斥模式，加上 USB：

| 模式 | 相机菜单 | 能用什么 | 拿不到什么 |
|---|---|---|---|
| **智能控制**（官方 App 同款） | 网络 → 使用智能手机控制 → 开/连接 | 遥控拍摄、LiveView、录像、卡内浏览、下载 JPEG/视频（走 ContentsTransfer） | RAW 原图（Sony 说明：RAW 会转 JPEG 再传） |
| **PC Remote**（IED 同款） | 网络 → PC Remote → Wi-Fi Direct | 遥控、LiveView、拍、**RAW 直传**、只拿「最新一张」(0xFFFFC001) | 卡内旧照片枚举（探针实测 AccessDenied） |
| **USB** | USB 连接 = MTP / PC Remote | MTP 读全卡（ARW 原图）；PTP 控制（同一套 PTP 编解码，换 transport） | 与 Wi-Fi 遥控互斥 |

> 关键点：**「全部」不能靠单一会话满足**。要「浏览旧片」用智能控制模式的 ContentsTransfer；要「RAW 原图」用 PC Remote 模式或 USB MTP。
> → App 必须做成**模式可切换的双会话**，并且 UI 上明确告诉用户当前模式能做什么（能力探测驱动）。
>
> 补充（待核实）：若 A7C 支持 `RemoteTransfer`（`0x923B`–`0x923E`，见 [REFERENCE_PROJECTS.md](REFERENCE_PROJECTS.md) §1.2），浏览卡内不必发 `0x9212`、相机保持可拍摄，「浏览旧片与拍摄互斥」可能被绕开；但 RAW 是否可经此取回同样待实测。

---

## 3. A7C 能给的功能清单

| 功能 | 可行 | 路径 |
|---|---|---|
| SSDP 发现 → dd.xml → 判定栈 | ✅ | 64321 / `DigitalImagingDesc.xml` |
| PTP/IP 握手 / 会话 / 事件 | ✅ | 15740 双连接 |
| LiveView 实时取景 | ✅ | `GetObject 0xFFFFC002` 轮询 |
| 静帧拍摄 | ✅ | `S1(0xD2C1)` Down/Up 或 `RequestOneShooting` |
| **录像起停** | ✅ | `MovieRecButton(0xD2C8)`，事件确认状态 |
| 曝光参数读写（M/A/S/P、ISO、快门、光圈、EV） | ✅ | `0xD2xx` 属性，先探测 `GetExtDeviceInfo` |
| 对焦（AF 区域、AF/MF、对焦驱动） | ✅ | 属性 + 按钮（`FocusStepNear/Far`、`AFMFHold`…） |
| 卡内浏览（按 Photo/Video 过滤） | ⚠️ 智能控制模式 | `SetContentsTransferMode(ON)` → 容器/对象枚举 |
| 下载 JPEG / 视频文件 | ✅ | `GetPartialObject` 分片（1 MB 步进） |
| 下载 ARW 原图 | ⚠️ PC Remote 模式 / USB MTP | 智能控制模式拿不到 |
| 删除相机内文件 | ❓ 待试 | PTP 标准 `DeleteObject 0x100B`；已知该机型链路上未提供删除入口 |
| 上传图片到相机 | ❌ | A7C 无此能力，官方 App 也没有 |
| 边拍边传（新拍自动下载） | ✅ | 事件 `ShootingFileInfo` + `0xFFFFC001` |

---

## 4. A7C 的机身硬数字（决定功能边界）

- 2420 万像素全画幅，单 SD UHS-I（不支持 UHS-II）
- 视频：4K 30p **8-bit 4:2:0**、Full HD 120p、S-Log2/S-Log3/HLG；**无 10-bit、无 4K60**
- **5GHz P2P 热点（本机 2.03 实测确认）**：手机连 `DIRECT-auE1:ILCE-7C` 时读到 `Frequency: 5825MHz`（5GHz 信道 165，Wi‑Fi standard: 5 / 802.11ac，Link speed 86 Mbps，RSSI −70），网关 `192.168.122.1`，手机 `192.168.0.7/16`。此前「2.4GHz? 待核实」的口径作废；历史 ≈1 MB/s 吞吐来自第三方参考机抓包，5GHz 热点下的**实际吞吐上限仍待实测**。第三方 SevenSee 文档称经其机内服务（固件 2.00）接入 5 GHz 路由器/热点后传视频约 4.8 MB/s——属「相机作 STA 接外部 5 GHz AP」场景，不可与 P2P 热点混为一谈
- 无 PlayMemories Camera Apps（不能往机身装插件）
- 一代 A7C **不在 Creators' App 支持列表**（只支持 7C II / 7CR）→ 官方 App 这条路只能继续用旧版（Imaging Edge Mobile）
- 已是索尼 Camera Remote SDK 支持机型（自 1.02.00）→ 路线 C 可用
- 有 `Wi-Fi` 的 PC Remote（PTP/IP），可用 `Imaging Edge Desktop` 同款协议

---

## 5. M0：开工前必须在 A7C 上验证的 4 件事

（每件 5~10 分钟，人工在相机/手机上操作；按项目约定我不代跑实机）

1. **配对入口**：相机「使用智能手机控制 → 连接」后，一台**没配对过**的设备（随机 GUID）发 `Init_Command_Request`，相机是直接 ACK，还是拒（`Init_Fail`）？相机屏幕上有没有「允许/确认」的弹窗？
   → 决定「首次配对」是做得成（App 内引导用户点相机确认）还是必须在已配对设备之后再复用其 GUID（不能合法复用）。
   → 已实测（2026-12-29，本机 2.03，本项目 App 探测屏）：随机 GUID 直接 `InitCommandAck`，相机无弹窗、无需官方 App 配对；设备描述 `X_PTP_PairingNecessity=Unnecessary`（参考机 2.02 为 `Necessary`）。
2. **卡内容器枚举**：智能控制模式 + `SetContentsTransferMode(ON)` 后，`GetContainer`/`GetContent` 能否列出卡内对象？`GetObjectInfo` 对 ARW 返回什么？
   → 决定「浏览旧照片」是否成立，以及能否下 RAW。
3. **删除**：PTP 标准 `DeleteObject(0x100B)` 在 A7C 上是否被接受（`0x2001 OK`）？
   → 决定「删除」是功能还是不提供。
4. **录像键**：`MovieRecButton(0xD2C8)` Down/Up 后，事件里能否收到录制起停状态（`0xC2xx`）？录像文件是否以 `0xFFFFC001` 出现？
   → 决定 M4 能不能按「按键 → 事件确认」的闭环做。

> 这 4 条也是抓包要覆盖的内容（加上 §1.2 的握手全序列与 §1.3 的一次下载）。

**参考项目带来的补充核实项**（人工在 A7C 上确认；来源见 [REFERENCE_PROJECTS.md](REFERENCE_PROJECTS.md) §5）：

- **5.** `GetDeviceInfo` 的 31 个操作码是否含 `0x923B`–`0x923E`（RemoteTransfer）。
- **6.** 录像键不生效的排查：记录当前 `0x500E ExposureProgram` 值/模式档位，切到视频档后重试 `0xD2C8`，观察 `0xD21D`（`Range 0..2`、`DispOnly`）是否出现 1/2；A7C 的 `0xD21F` 是 FELock 指示，不是新机型的录像状态。
- **7.（真机已可出帧）** `GetObject 0xFFFFC002` 实际帧格式：2026-12-29 取景页经该路径连续取帧并显示（M3 三档宽松解析兜底）；帧头具体长度（8/16 字节 / 仅有 SOI）未记录，待抓包补。
- **8.（已实测闭环）** 相机是否支持 5GHz 热点：**是**。2026-12-29 本机 2.03 原厂 P2P 热点 `DIRECT-auE1:ILCE-7C` 实测 `Frequency: 5825MHz`（5GHz 信道 165），见 §4。仍待实测的是 5GHz 热点下的实际吞吐上限；SevenSee 自述的 ~4.8 MB/s 属「相机作 STA 接外部 5 GHz AP + 其机内服务」场景，不可直接套用。

---

## 6. 只有一台 A7C 的风险与对策

1. **无法做跨机型回归** → 所有能力必须由**探测**决定，而非写死：
   - 启动时读 `GetDeviceInfo`（303 字节）+ `GetExtDeviceInfo`（260/258 字节），把相机实际上报的属性（A7C 2.03 实测 96–97 项，随相机状态浮动，见 §1.2）作为能力位；
   - UI 由能力位驱动（不支持的功能灰掉并写明原因）。
2. **A7C 的怪癖会被当成通用行为** → 所有 A7C 特有常量/时序集中到一个 `A7cProfile`（device profile），代码里其它地方只依赖接口。
3. **开源后靠社区补机型** → 内置「导出诊断包」（设备描述 XML + 属性表 + 会话日志，脱敏后），读者可直接提交 issue。
4. **第三方实测只信一家的**（本文引用的 wiredraw）→ 自己抓一次 pcap 复核：A7C 的 0x9201/0x9202/0x9209 初始化 blob 与 1MB 分片步长。

---

## 7. 一句话总结

A7C 足够撑起一个「连接 → 取景 → 拍照/录像 → 浏览 → 下载」的完整闭环，协议栈与主路线完全一致；
**「RAW 原图 + 卡内旧片浏览」要双模式、删除待验证、上传做不到**。
单机测试的代价是必须把「能力探测」和「device profile」从第一行代码就做对。
