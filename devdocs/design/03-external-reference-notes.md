# 03 · 外部参考项目笔记（来源与核实状态）

> 状态：调研记录（2026-12-29）
> **迁移说明（2026-12-31）**：本笔记中出现的 `docs/spec/`、`docs/sony-official/` 均为当时的历史路径；协议规格与官方资料转写已全部重写整理迁出至 `G:\git\sony-camera-protocol`（`INDEX.md` / `docs/` / `CODE_MAP.md`，见 `AGENTS.md` §7.3）。历史条目保留原表述作为留痕，查当前事实请去该项目。
>
> 用途：满足 `AGENTS.md`「新增任何协议知识，必须能说出依据」的留痕。对外评估见 [`docs/REFERENCE_PROJECTS.md`](../../docs/REFERENCE_PROJECTS.md)；此处只记「哪条事实来自哪里、核实到什么程度、对本项目什么影响」。
> 来源为公开 GitHub 仓库（SC/ACL/ALS 为 GPL-3.0；SSE 无源码、无许可证，仅公开文档），**只取协议事实、产品自述与思路，不拷代码/截图**；本地只读副本：`/media/edo/data/git/{SonyCompanion,a7c_custom_lut,a7c-lut-studio,sevensee}/`（`git clone --depth 1` 浅克隆，参考用，不入本仓库）；调研期间的临时副本仍在 `/tmp/ref-projects/`。逐文件、带行号的只读代码地图与核对发现的矛盾见 [04-reference-code-map.md](04-reference-code-map.md)。

## 来源清单

| 代号 | 仓库 | 本地副本（浅克隆，参考） | 主要文件 |
|---|---|---|---|
| SC | Zephyr73/SonyCompanion | `/media/edo/data/git/SonyCompanion/` | `docs/PROTOCOLS_AND_HARDWARE.md`、`docs/ARCHITECTURE.md`、`core/ptp/.../{PtpConstants,SonyRemoteTransferParser,PtpIpSession,PtpIpDiscovery,SonyLiveViewParser,SonyExtPropParser,MediaSessionActor,MediaDownloadRunner,MediaThumbnailCache,MediaStoreSaver}.kt`、`core/ble/.../SonyBleConstants.kt`、`app/.../SonyQrParser.kt`、`app/.../CameraConnectionController.kt`、`app/.../LiveViewController.kt` |
| ACL | edwardvon/a7c_custom_lut | `/media/edo/data/git/a7c_custom_lut/`（重点 `src/mods/phonelink/`） | `src/mods/phonelink/IMPLEMENTATION.md`（经 WebFetch 全文）、`API.md`、`PATCH_PATH.md` 等 |
| ALS | chanhf/a7c-lut-studio | `/media/edo/data/git/a7c-lut-studio/` | `README.md`、`AI_DEPLOY.md`、`NOTICE.md`、`android-app/app/src/main/assets/www/dlna.js`、`camera_link.js`、`SonyBleWake.java` |
| SSE | ProductivityToys/sevensee（SevenSee） | `/media/edo/data/git/sevensee/` | `README.md`、`docs/INSTALL_GUIDE.md`（仓库仅此二文档 + 截图，无源码/无 LICENSE） |

## 作者与致敬（转记）

- SC：作者 Zephyr（`Zephyr73`）；README 致谢/推荐 Vereș Deni-Alex；第三方库见其 `THIRD_PARTY_NOTICES.md`。
- ACL：作者 edwardvon；README 致谢 dino2048（`ZV-E10-Custom-LUT`）、751K（`sony-look-bridge`）、ma1co（`Sony-PMCA-RE`）。
- ALS：作者 Evan（`chanhf`）；README 致谢 edwardvon、kalicyh（`ImagingEdge-Next`，MIT）、Zephyr73、nolan2628（`ZVE10-Plugin`）、HYPOXIC、王总、郑星星儿、cmsang、a7c 交流群开发者们；`NOTICE.md` 另致谢 `chanhf/sony-a7c-playback-focus-2.03`、`chanhf/sony-a7c-dualhud-2.03`、`yyffqq261020-yu/sony-a7c-fw203-adapter`、`zxc8023xiao-cell/a7c-look-focus-dualexp`。
- SSE：作者/团队 Productivity Toys（GitHub `ProductivityToys`）；README「Contributors & Acknowledgements」致谢 @SummerMrX（夏天）。
- 以上已同步到 `docs/REFERENCE_PROJECTS.md` §1/§2/§3/§4 与 §6，以及根 `README.md`「参考项目与致谢」。

## 事实条目

| # | 事实 | 来源 | 核实状态 | 本项目影响 |
|---|---|---|---|---|
| 1 | `0x923B` 日期列表 `[slot]` → `i32 count + i64 UTC ms[]`；`0x923C` `[afterLo, afterHi, 100, slot, 0]` → `0x90B 头 + u32 count` + 条目/文件元数据（`fileId u16`、路径、格式、大小 `u64`、32B UMID、媒体参数），跳过 `0xBA82` XML；`0x923D` `[contentId, fileParam, offLo, offHi, sizeOrEndBit]` 4MB 分片、末片 `size \| 1<<31`；`0x923E` `[contentId, (slot<<24)\|fileId, type]`（type 1 缩略图 / 2 约 1616×1080） | SC `PtpConstants.kt`、`SonyRemoteTransferParser.kt`、`docs/PROTOCOLS_AND_HARDWARE.md` | 6700 实测（第三方）；**A7C 未测** | M5/B2 ② 候选主路径（不锁相机） |
| 2 | RemoteTransfer 判定：`operationsSupported` 含 4 码；握手 `Connect 1/2 → GetExtDeviceInfo → Connect 3`，不发 `0x9212` | SC `PtpIpSession.kt`、`PtpObjectParser.kt` | 同上 | 需先核对 A7C 31 个操作码 |
| 3 | `0x9212` 会锁相机（屏幕「导入中」、快门不可用） | SC `docs/PROTOCOLS_AND_HARDWARE.md` §「0x9212 locks the camera」 | 6700 实测；A7C 实验侧证：`0x9212` 被接受后枚举仍 `0x2013` | 支持本仓库改用 RemoteTransfer 的动因 |
| 4 | Wi-Fi PTP/IP 仅允许一个活动会话；第二连接 Init 失败 type=5；单线程 actor 三级优先级 | SC `docs/ARCHITECTURE.md`、`MediaSessionActor.kt` | 6700 实测 | M2/M5 并发模型参考 |
| 5 | `GetObject 0xFFFFC002` 解析三档（SOI 开头 / `u32 jpegOff + u32 jpegSize` / 扫描 SOI-EOI）；`0xD221` 可写且为 0 则写 1 | SC `SonyLiveViewParser.kt`、`LiveViewController.kt` | 6700 实测；**A7C 帧格式未核对** | M3 解析兜底（与 `docs/spec/07` §1.2 16B 头并存待实测） |
| 6 | `0x9209` 记录 `formFlag==2` 后若 `u16 < 0x0200` 则还有第二组「当前启用选项」枚举 | SC `SonyExtPropParser.kt` | 6700 实测；A7C 97 条未触发（FormFlag 仅 0/1/2 且解析耗尽） | 解析器多机型容错项，暂不动 |
| 7 | `0x9205` 写后常需延迟重读（约 80ms），连续写间隔约 25ms | SC `SonySdioProtocol.kt` / `SonyRemotePropCodec.kt` | 6700 实测 | M4 写入时序参考 |
| 8 | `0x500E` 模式判定：低 16 位；Movie `0x78051..0x78054`、S&Q `0x98059`、Auto `0x8000/0x8001/0x8054/0x8059`、SCN 低 16 位 `0x8010..0x801F`；切视频优先 `0x8053` 再 `0x8050` | SC `SonyRemotePropCodec.kt`、`PtpConstants.kt` | 6700 实测；A7C dump `0x500E` enum 含 `0x78050`、`0x98059` 等，语义近似但值集合不同 | B2 ④ 录像键排查方向；M4 需按 A7C 实测值 |
| 9 | 6700 上 `0xD21D`=Drive Mode、`0xD21F`=Recording State（1=idle,2=recording / 老式 0/1）；**A7C dump：`0xD21D`=Movie Recording State（Range 0..2，DispOnly）、`0xD21F`=FELock** | SC 常量 vs 本仓库 `a7c_2.03_properties.bin`（`/tmp/decode_a7c.dart` 解码） | A7C 实测（dump）；语义解释待实测 | 不可跨机型套用属性码；B2 ④ 疑点保留 |
| 10 | 发现：先 `192.168.122.1` 的 15740/22，再 SSDP M-SEARCH，再并发扫 `/24`（接口优先级、跳过 VPN/蜂窝）；15740 开或 22 非 OpenSSH/dropbear 即判 Sony | SC `PtpIpDiscovery.kt` | 6700 实测 | M2 自动发现参考（A7C 走 64321 `DigitalImagingDesc.xml` 亦可） |
| 11 | `WifiNetworkSpecifier` + 移除 `NET_CAPABILITY_INTERNET` 的 `NetworkRequest`；到 `192.168.122.1` 的 Socket 必须用 `network.socketFactory` | SC `CameraConnectionController.kt`；ALS `MainActivity.java` | 两者实测 | M2 必做细节 |
| 12 | 扫码：`W01:S:<ssid>;P:<pw>;C:<model>;M:<mac>;`（补 `DIRECT-`、`:<model>`）与 `WIFI:`（`\;`/`\:` 转义）；ALS 另支持 `CAMERA:IP:...;PORT:...`/JSON/URL/裸 `ip:port` | SC `SonyQrParser.kt`；ALS `camera_link.js` | SC 实测；ALS 实现 | M2 扫码连接 |
| 13 | BLE 服务 `8000CC00` 特征 `CC01/CC02/CC05/CC06/CC07/CC08/CC09/CC0A/CC0B/CC0C`；A7C 2.02 **只有 CC01/CC02/CC05/CC06/CC07**，写 CC02 返回 GATT `0x90`；凭据 `[len+2,0,0]+串` | SC `SonyBleConstants.kt`；ACL `API.md`、`IMPLEMENTATION.md`；ALS `SonyBleWake.java` | A7C 2.02（第三方实测）；A7C 2.03 未单独核对 | V1 不依赖 BLE；连接页应说明 A7C 无法纯 BLE 唤起热点 |
| 14 | 原厂 DLNA 只暴露 `.JPG`；`/ORG_<name>.ARW` 返回 404；装模组打运行时补丁后才 200 且 Content-Type 仍 `image/jpeg` | ACL `IMPLEMENTATION.md`、`PATCH_PATH.md`；ALS `NOTICE.md`/`dlna.js` | A7C 2.02/2.03 实测（第三方） | 无模组时 DLNA 拿不到 RAW；V1 RAW 仍走 PC Remote/USB |
| 15 | DLNA 64321 流程：`DmsDescPush.xml` → `X_TransferStart` → `X_GetPushRoot` → `Browse` 日期目录（`YYYY-MM-DD`）→ 取图；`XPlsDesc.xml` 无 `X_GetContentList`；`SortCriteria` 必须为空；单页约 50；升序尾读；资源 `TN_/SM_/LRG_/ORG_` 同 objectId 查询串；视频 `ORG_CLIP*.MP4` | ALS `dlna.js`、`README.md`、`AI_DEPLOY.md` | A7C 2.03 实测（第三方） | M5 备选只读通道（JPG/视频）；与 PTP 遥控互斥，不排期 |
| 16 | A7C NFC 标签 `application/x-sony-pmm`（`android.com:pkg=com.sony.playmemories.mobile`）；WSC TLV SSID `0x1045`、Key `0x1027`、MAC `0x1020`；FeliCa 无 NDEF 回退 BLE | ALS `MainActivity.java`、`README.md` | A7C 实测（第三方） | M2 可选 |
| 17 | 5GHz 优先：API 34+ `setPreferredChannelsFrequenciesMhz`，API 31–33 `setBand(5G)` 后约 15s 回退；需 `CHANGE_NETWORK_STATE`、`is5GHzBandSupported()`；`Network.openConnection` | ALS `MainActivity.java`、`AI_DEPLOY.md` | ALS 实测；**A7C 2.03 原厂 P2P 热点已实测 5GHz / 5825MHz**（2026-12-29 本机 `adb` 读 `Frequency`） | M2 吸收 API 用法；5GHz 吞吐上限仍待实测 |
| 18 | 下载/缓存/落盘：4MB 分片、`GetPartialObject` 512KB 头取 EXIF（TIFF 兜底）、缩略图只取可视区、内存/磁盘 LRU、流式 + `IS_PENDING` 写相册、SAF 截断模式写 | SC `MediaDownloadRunner.kt`、`MediaThumbnailCache.kt`、`MediaStoreSaver.kt` 等 | 6700 实测 | M5 工程参考 |
| 19 | 模组侧 7790 HTTP 安全：静态 token、5 次失败冷却 10s、64KB 体上限、空闲 10 分钟超时 | ACL `API.md`、`phonelink/README` | 模组实测 | 未来若做本地 HTTP 服务参考 |
| 20 | 上游许可：ALS `NOTICE.md` 指出 DLNA 流程与扫码规则另参考 `kalicyh/ImagingEdge-Next`（MIT） | ALS `NOTICE.md` | 文档声明 | 若细读 DLNA 协议，优先看 MIT 项目 |
| 21 | SevenSee 为 A7C「机内服务 + 配套 App」：机内服务经 USB 服务模式安装（下载器自动校验型号与固件指纹），安装需固件 **2.00**（初代 ILCE-7C），设第 7 页触控菜单；提供卸载与 SD 根目录 `SEVENSEE.OFF`/`SEVENSEE.DISABLE` 紧急旁路；SD 卡照片/视频声明只读；OTA 包 `.svsota` 校验签名 | SSE `README.md`、`docs/INSTALL_GUIDE.md`（v0.5.0-beta.2） | 第三方自述，未复核；仓库无源码/无许可证 | 机内服务/固件改造路线：**不采用**（超纯客户端路线） |
| 22 | 配对入口：机内第 7 页「配对新设备」；App 支持蓝牙附近发现 + 6 位数字验证码 / 扫配对二维码 / 同局域网 IP 配对；安装器可自动完成配对 | SSE `docs/INSTALL_GUIDE.md` §五 | 第三方自述 | 仅 M2 交互参考；本项目 PTP 是 GUID 绑定且 2.03 免配对，不照搬 |
| 23 | Wi-Fi 配置：App 经蓝牙扫描并下发路由器密码（免相机屏输入），支持连手机热点 | SSE `docs/INSTALL_GUIDE.md` §五 | 第三方自述，依赖其机内服务 | 本项目无 BLE 配网能力（A7C 无 `CC08`），仅记录 |
| 24 | 速度自述：5 GHz Wi-Fi 下传视频约 ~4.8 MB/s，2.4 GHz 约 ~1 MB/s（快 3–5 倍） | SSE `docs/INSTALL_GUIDE.md` §五、§七 | 第三方自述，未复核；场景为相机作 STA 接入 5 GHz 路由器/手机热点且依赖机内服务 | 本机原厂 P2P 热点已实测 5GHz，但该 ~4.8 MB/s 场景不同、吞吐上限仍待实测 |
| 25 | 一键反馈：整理本地脱敏诊断信息（不含 Wi-Fi 密码/配对密钥）跳转 Discord/GitHub | SSE `docs/INSTALL_GUIDE.md` §七 | 第三方自述 | 与本项目「脱敏诊断包」方向一致 |
| 26 | `0x923C` 精确布局：`0x90` 偏移 `contentCount` + 每 content 68B 头 + shotMark/fileCount + 每 file（`fileId u16` / 路径 / format / size u64 / 32B UMID / 可选图像/视频 `0x4C`B/音频 `0x10`B 参数）；合成 handle `((slot&3)<<29)^((fileId&0x1F)<<24)^(contentId&0xFFFFFF)`；翻页每 100 条 × 8 日期窗口 | SC `SonyRemoteTransferParser.kt:23-193`、`MediaCatalogScanner.kt:274-303` | 6700 实测（第三方）；**A7C 未测** | 若 A7C 31 操作码含 `0x923B`–`0x923E`，M5 可直接按此实现解析；代码地图见 `04-reference-code-map.md` §1.3 |
| 27 | DLNA 64321 无自定义 `X_*` HTTP 头（`X_*` 是 SOAP action 名）；UA `ImagingEdge4Linux`；发现顺序 `DmsDescPush.xml → dd.xml → DmsDesc.xml`；ORG URL `/ORG_<stem>.<ext>?!<oid>!http-get:*:image/jpeg:DLNA.ORG_PN=NONE!!!!!`（`-`/`*`/`:` 转 `%2d`/`%2a`/`%3a`）；`rawDerived=true` 不等于有 RAW，404 属预期 | ALS `dlna.js:9-28,305-364,406-428,430-515` | A7C 2.03 实测（第三方） | M5 备选只读通道实现细则；修正早前「X_* 头」表述 |
| 28 | 扫码载荷全集：`WIFI:`、`W01:`（有 `C` 时 `DIRECT-${S}:${C}`）、`CAMERA:IP:...;PORT:...;NAME:...`（PORT 默认 64321）、JSON、URL、裸 IPv4[:port]、通用键值；`\;`/`\\` 转义；Wi‑Fi 密码不写 localStorage | ALS `camera_payload.js:60-161,242-250`、`camera_link.js:30-32,58` | ALS 实现（A7C 2.03 配套 App） | M2 可选扫码入网增强 |
| 29 | NFC MIME 全集 `application/vnd.wfa.wsc` / `vnd.sony.cam` / `vnd.sony.camera` / `com.sony.cam` / `x-sony-pmm`；WSC TLV `0x1045` SSID / `0x1027` Key / `0x1020` MAC；Sony PMM 样例头 `00 01 00 01`、SSID `0x1010`、密码 `0x1001`；`android.com:pkg=com.sony.playmemories.mobile` 可能被官方 App 抢默认 | ALS `AndroidManifest.xml:52-84`、`MainActivity.java:191-329`、`camera_payload.js:199-289,317-324` | A7C 实测（第三方） | M2 可选 NFC 入网参考（V1 未承诺） |

## 针对已出现问题的定向检索（2026-12-30）

> 触发：`AGENTS.md` §5 步骤 2（功能开发前先查参考项目经验）。范围 = 本会话已出现的问题：D31 快门不出片、tid 迟到响应雪崩、取景轮询干扰、Wi-Fi 二次确认框/陈旧 suggestion/密码记忆。
> 只记「来源定位 + 协议事实/思路 + 核实状态」，不拷贝源码、注释、命名；SC/ALS 为 GPL-3.0，`imedecode` 为 clean-room 只读反编译参考。

| 问题 | 检索来源 | 找到的答案 / 事实 | 核实状态与落点 |
|---|---|---|---|
| **D31：S2 返回 0x2001 但不出片** | SC `core/ptp/.../SonyRemoteSession.kt:374-400` `pulseS1FocusLocked`；`PtpConstants.kt:133`；官方 `EnumFocusIndication$EnumUnboxingLocalUtility.java`、`FocusStatusController.java`；官方 `StillShootMode.java:29-50`、`AbstractShootMode.java:224-226` | **按 `focusIndication (0xD213)` 等合焦，而不是固定半按延时**：SC 在 S1 Down 后先等 220ms，再每 110ms 读 `0x9209` 全量属性，命中 `currentValue == 2 / 5 / 6` 才抬 S1，最多 650ms；官方枚举 `mValue` 为 2=`[AF-S]Focussed, AF Locked`、5=`[AF-C]Tracking`、6=`[AF-C]Focussed`（3/7 为低对比未合焦），与 SC 判定一致。官方 `StillShootMode` 为 ActionDown 按住 S1、ActionUp 时 `press S2 → release S2 → release S1`（按住式），`cancelAutoFocus()` 即 `releaseButton(S1)` | **三方交叉一致，A7C 待实测**。本仓库 `shooting_controller.dart` 现为固定 `halfPressHold=900ms` 盲等，且 S2 后已打印 `focusIndication` 诊断行但未用于决策 → 应改为「S1 期间轮询 `0xD213`，命中 2/5/6 再发 S2，超时上限约 650ms」，并保证异常路径总释放 S1 |
| **相机可能被软件锁住快门** | SC `docs/PROTOCOLS_AND_HARDWARE.md:85-92`、`AGENTS.md:84-85`；SC `PtpConstants.kt:61` | `0x9212 (SDIO_SetContentsTransferMode)` 会让机身进入 ContentsTransferMode（LCD「正在从连接的设备导入影像」），**禁用快门释放**，并导致 `0x100A` 缩略图失败/单 socket 卡住；SC 用 RemoteTransfer 且明确「不重新引入 0x9212」 | 6700 实测（第三方），A7C 未测。本仓库 `camera_session.dart:536` / `diagnostics.dart:214,371,469` 有该操作，正常连接路径 `runExperiments:false` 不发；**真机排查项**：确认相机 LCD 没有「导入中」字样，且诊断流程结束后已发 `mode=0` 关闭 |
| **取景轮询与快门争用 / 连续错误预算** | SC `SonyRemoteSession.kt:81,255-301,463-550,608-618`；`docs/PROTOCOLS_AND_HARDWARE.md:227-241` | 单线程 `SonyRemoteActor`：取景 `GetObject(0xFFFFC002)` 轮询与 S1/S2/属性写全部 `enqueueOp` 串行；`MAX_CONSECUTIVE_ERRORS=15`、`MAX_TRANSPORT_ERRORS=2`、帧间 `withTimeoutOrNull(5L)`、空闲属性同步 3500ms；`0x9205` 写后 80–120ms 重取、连续写间隔 20–25ms | 6700 实测，思路与本仓库 `TransactionEngine` 串行队列 + `LiveViewPoller.errorBackoff` / 15 次致命错误预算 + `runExclusive`/`runWithPollingPaused` **独立实现一致**（交叉验证，非新答案） |
| **tid 迟到响应雪崩（GetObject 超时后连锁 tid 失配）** | SC `PtpIpSession.kt`（事务/分帧/Probe 处理） | 未见显式「忽略旧 tid 迟到帧」的记载；SC 以 `OpenIpConnection` 抽象 + actor 串行规避重入 | **未命中**。本仓库 `TransactionEngine` 忽略 `tid < 当前 tid` 的迟到帧属自主结论，参考项目无直接依据 |
| **Android 12 系统确认框 / 无确认连接** | ALS `MainActivity.java:440-515`（`requestCameraWifi`）、`615-669`（`connectWifiInternal`）；SC `CameraConnectionController.kt:553-619`；`03` #11、`04` §1.3 | 两者主路径都用 `WifiNetworkSpecifier` + 去掉 `NET_CAPABILITY_INTERNET` 的 `NetworkRequest`；ALS `onUnavailable` 文案自承「可能密码不对、热点未启动或**你取消了授权提示**」→ 这类项目**接受**系统确认框，没有「完全无框」的答案。ALS 另有 `Settings.ACTION_WIFI_ADD_NETWORKS` + `EXTRA_WIFI_NETWORK_LIST`（把 `WifiNetworkSuggestion` 交给系统设置页保存），保存后成为系统 saved network，可由 `enableNetwork` 静默复用；Android 7–9 直接 `WifiConfiguration` + `disconnect/enableNetwork/reconnect` | ALS/SC 实测（非 A7C 专属）。可解释本会话观察到的 `DI1776D531`（`cuid=1000` 的系统侧配置）与 `tryEnableSavedNetwork` 按精确 SSID 找不到配置的困境；`ACTION_WIFI_ADD_NETWORKS` 是「一次性系统保存 → 之后免确认」的官方候选路径，会打开设置页，**尚未采用** |
| **Wi-Fi 密码记忆 / 陈旧 suggestion** | ALS `camera_link.js:30-32,58`；ALS `camera_payload.js:60-161`；SC `SonyQrParser.kt:14-74` | ALS 明确 **Wi-Fi 密码不写 localStorage**；改用扫码 `W01:S:<ssid>;P:<pw>;C:<model>;` / `WIFI:` 一次拿到 SSID+密码（SC 同款解析），从源头避开密码持久化与陈旧配置 | 与用户「记住密码」要求相反，登记为**隐私风险对照**；扫码入网可作 M2 可选增强，未采用 |
| **5GHz 热点 / 失败原因区分** | ALS `MainActivity.java:368-430,511-529`；`03` #17、`04` §3.2 | API 34+ `setPreferredChannelsFrequenciesMhz`、31–33 `setBand(5G)` 严格 15s 后不限频段重试；`onUnavailable` 明确区分「密码不对 / 热点未启动 / 用户取消授权」 | 与本仓库新加的 `hotspot_missing` / `join_failed` 失败原因分流**思路一致**；本机 A7C 2.03 原厂热点 5GHz 已实测 |

结论：D31 快门问题**有可直接落地的答案**（`0xD213` 合焦门控 + 排查 `0x9212` 锁机身状态）；Wi-Fi「完全无系统确认框」在参考项目里**没有现成答案**（SC/ALS 都走 specifier 并接受确认框），只给出 `ACTION_WIFI_ADD_NETWORKS` 与扫码入网两条候选；tid 雪崩**未命中**；取景串行模型与失败原因分流得到独立交叉验证。以上均未改代码，待用户决定是否实施。

## 源码核对中的矛盾（以源码/实机为准）

逐文件行号级代码地图见 [04-reference-code-map.md](04-reference-code-map.md)。核对发现以下公开资料互相冲突，登记以防误引：

- SC 白平衡 `0x5005` 的 `0x8010/0x8011`：`docs/PROTOCOLS_AND_HARDWARE.md:123` 记 SHADE/CLOUDY，`SonyRemotePropCodec.kt:129-130` 记 Cloudy/Shade，相反 → 以实机 enum 为准，不写死到 A7C。
- ALS `NOTICE.md:11` 提及上游 MIT 项目的 `X_GetContentList`，但当前 `dlna.js:1-2,462,1333-1342` 明确 A7C 2.03 无此 action → 取 `dlna.js`。
- ALS `android-app/README.md:183-186` 残留「蓝牙唤醒已移除」旧文字，与当前 Manifest、`SonyBleWake.java`、v0.3.9+ 根 README 冲突 → 取源码。
- SSE `README.md:11`（0.6.0 beta）与 `docs/INSTALL_GUIDE.md:1`（0.5.0‑beta.2）版本差 → 安装指南可能滞后。
- SC 全仓无 ILCE‑7C / A7C 实机记录，所有结论基于 α6700 → `0xD201`、`0xD21D`、`0xD21F`、`0xD23F`、PP7–9、`0xD15D` 等属性语义**不可外推**。

## 不采用

- 机身模组、固件内存补丁、固件符号/偏移、第三方固件运行库（ACL/ALS 的 `camera-module`、`PATCH_PATH.md` 细节）——超出「纯客户端、不碰固件」路线，且触及 clean-room 红线，不转录、不实现。
- 任何 GPL-3.0 源码、注释、命名、资源文件。


## 相机侧「不活跃自动关闭 Wi-Fi」定向检索（2026-12-31 03:19）

用户问题：「相机本身有没有防止关闭 wifi 的功能？我看他不活跃一会就会关闭，我需要在 app 活跃时阻止这个」。按 `AGENTS.md` §5 步骤 2 检索：

- **官方 `imedecode`（A7C 相关，clean-room 只读，已核实源码）**：`ptpip/property/value/EnumWiFiPowerOffEnableStatus.java` 定义 `0xD296`（`EnumDevicePropCode.WiFiPowerOffEnableStatus(53910, "WiFi Power OFF Enable Status")`）取值 `DISABLE=0` / `ENABLE=1` / `UNDEFINED=255`。`wifi/WiFiOffCommandUtil.java` 的 `sendWifiOffCommand()` 读该属性 `mCurrentValue` 与 `mIsEnable`，若 `!= ENABLE` 则 Toast「**常時接続がONです。**」（始终连接开启）并**拒绝发送断电命令**；若 `== ENABLE` 则「常時接続がOFFです。」并 `pressButton/releaseButton(EnumButton.WiFiPowerOff)`。`EnumControlCode.WiFiPowerOff(53992)=0xD2E8`，`onMtpInitialized` 用 `deviceInfoDataset.mTab.contains(EnumControlCode.WiFiPowerOff)` 判 `isSupported`。**官方只读该属性、从不写它**——它是机身菜单「常時接続」的状态镜像，是否可写未核实，标「待实测」。
- **SonyCompanion `docs/PROTOCOLS_AND_HARDWARE.md`（α6700 / 通用 Sony，文档核实）**：BLE `0xCC08 (WIFI_ON)` 写 `[01]` 唤醒相机 AP、写 `[00]` 关闭；`0xCC09 (CAMERA_STATUS)` tag `0x0001` = Wi-Fi 模块状态（0 Terminated / 1 Launching / 2 Launched / 3 Terminating）；`disconnectWifiDirect` 用 `0x9207` 发 `0xD308 WifiDirectModeOff` + `0xD2E8 WifiPowerOff`。**Critical note**：必须把 `Network.socketFactory` 传给 Socket，否则 Android 会把 `192.168.122.1` 路由到蜂窝数据。文档 §3 亦记 `0x9212` 会让机身进入「导入中」禁用快门。§末尾记异步事件让 **idle polling 降到 3.5s**（可借鉴的会话级保活间隔）。
- **a7c-lut-studio `android-app/CHANGELOG.md`（A7C 实机，文档核实）**：`SonyBleWake.java` 明确 **A7C 的 BLE `8000CC00` 没有可用 `CC08/CC09`**，`CC02` 探测会被 `0x90` 拒绝；A7C 走 CC01/CC02/CC05 CCCD 通知订阅触发 PHONELINK，再轮询 `CC06`(SSID)/`CC07`(密码)；`WAKE_TIMEOUT_MS=34000`。**不可借鉴**：对 A7C 用 BLE `CC08` 反复唤醒（特征不存在）。
- **本仓库现状**：`packages/protocol/lib/src/model/device_property_code.dart` 已有 `wifiPowerOffEnableStatus = 0xD296` 常量与名称表，**但全仓无任何引用**；`CaptureSession.refreshProperties()` / `setProperty()` 已具备读写能力（`PropertyEditor.write` 会先 `validateWrite`）。`docs/spec/06-events-and-controls.md` 仅记 `0xD2E8 WiFiPowerOff`。

**结论（可用于设计）**：相机侧确有「始终连接」机制，但由机身菜单控制，App 不能可靠写入（官方只读，标待实测）。App 侧能做的、**与参考项目一致**的是：① 周期性 PTP 会话活动（SC idle polling 3.5s / 官方取景流）让机身不判定「无操作」；② 读 `0xD296` 把「常時接続 ON/OFF」呈现给用户，OFF 时引导去机身菜单开启；③ 绝不发 `0xD2E8`（我们的代码本来就不发）。BLE 唤醒对 A7C 不可用。手机侧 `WifiLock` / 网络哨兵属另一层，见 `IMPLEMENTATION_PLAN.md` §11.6。


## 「0xD296 / 0xD2E8 出处」与官方 API 资料核查（2026-12-31 03:45）

用户追问「你查到的这个指令是哪里来的，官方是否有 API 资料」。**完整出处链（精确到文件）**：

1. **码值定义（唯一权威来源，clean-room 只读）**：`G:\git\imedecode/decompiled/sources/com/sony/playmemories/mobile/ptpip/base/transaction/EnumDevicePropCode.java:145` → `WiFiPowerOffEnableStatus(53910, "WiFi Power OFF Enable Status")`，53910 = `0xD296`；同目录 `EnumControlCode.java:36` → `WiFiPowerOff(53992)` = `0xD2E8`。机器可读副本 `G:\git\imedecode/ptpip_enums.json:4204-4206`（53992）、`:4978-4980`（53910）。
2. **取值枚举**：`.../ptpip/property/value/EnumWiFiPowerOffEnableStatus.java` → `UNDEFINED=255 / DISABLE=0 / ENABLE=1`（`Companion.valueOf(int)` 按 `& 0xFFFF` 匹配）。注意语义是反的：`ENABLE=1` 表示「允许 Wi-Fi 断电」= 机身「常時接続」**关**；`DISABLE=0` = 常时连接**开**。
3. **用途证据**：`.../wifi/WiFiOffCommandUtil.java` 的 `sendWifiOffCommand()` 从 `getAllDevicePropInfoDatasets().get(EnumDevicePropCode.WiFiPowerOffEnableStatus)` 读 `mCurrentValue` 与 `mIsEnable`，`!= ENABLE` 时 Toast「常時接続がONです。」并**拒绝下发** `pressButton(EnumButton.WiFiPowerOff)`；`== ENABLE` 时提示「常時接続がOFFです。」并按下/释放该按钮。`onMtpInitialized` 用 `deviceInfoDataset.mTab.contains(EnumControlCode.WiFiPowerOff)` 判能力。**官方 app 全程只读该属性、从不写它**。
4. **本仓库落点**：`packages/protocol/lib/src/model/device_property_code.dart:129` 常量、`:375` 名称表（来自 A7C 属性表 139 项）；`docs/spec/06-events-and-controls.md:75` 记 `0xD2E8 WiFiPowerOff` 控制码；本轮新增 `app/lib/data/live_view_controller.dart:166-168,344-355` 读取并暴露 `alwaysConnected`。
5. **第三方旁证**（非码值来源）：`SonyCompanion/core/ptp/.../PtpConstants.kt` 与 `docs/PROTOCOLS_AND_HARDWARE.md` 的 `0xD308 WifiDirectModeOff + 0xD2E8 WifiPowerOff` 断开流程。

**官方 API 资料核查结论**：Sony 有三套官方资料，但**没有一套公开 `0x92xx` / `0xD2xx` 原生码表**：
- Camera Remote SDK（2.02.00，ILCE-7C 在列）＝高层 C++ API，面向 PC；
- Camera Remote Command（2.02.00，2024.1.0 起支持 PTP-IP，ILCE-7C 在列）＝`SDIO_*` 命令名/语义/示例的 Command Reference，是最接近的官方出处，**需选地区 + 同意 LICENSE AGREEMENT + 填登记表**发放，无静态直链（`pro.sony` 下载页本机返回 `Access Denied`），本次未取得；
- Camera Remote API beta v2.40（已下架，HTTP/JSON，A7C 不在列）。
- 已下载 4 份官方 PDF 存 `docs/sony-official/`（索引与 SHA-256 见其 README），解压全部 PDF 流检索 `D296` / `0xD2E8` / `SDIO_` / `0x9207` 均**无命中**，反证码值并非来自官方公开文档。
- 官方 Command Reference README 另有提示：2027 年起部分机型可能无法使用 Camera Control PTP 2 指令，不建议作为推荐用法。

**因此 `0xD296` 的正确定性**：来自对官方 app 的 clean-room 只读枚举表（协议事实），机身菜单「常時接続」的状态镜像；不是官方 API 文档公开的指令，也**不应**把它当作可写的「阻止 Wi-Fi 关闭」开关。


## 参考项目协议资料定向盘点（2026-12-31 04:12）

用户追问「另外你从参考程序里能否找到参考协议相关的内容」。按 §5 步骤 2 全库检索后结论：**能，且比 `docs/sony-official/` 的 4 份官方 PDF 完整得多**——官方公开资料没有 `0x92xx`/`0xD2xx` 原生码表，参考项目里则有三档：

1. **规格与码表**（`imedecode/docs/PTP_IP_PROTOCOL.md` 381 行 12 章 + `ptpip_enums.json` 76 枚举 / 1139 项）：操作码全表、`0x9209` 数据集格式、`0x9207` 控制协议与 31 控制码、LiveView 两条路径、完整拍照调用链；是 `docs/spec/` 7 篇的改写依据。
2. **开源实现与实测**（SonyCompanion `docs/PROTOCOLS_AND_HARDWARE.md` 264 行 + `core/ptp` 25 主源 / 15 单测）：`0x9212` 锁相机教训、`0x923B`–`0x923E` RemoteTransfer 精确布局、Picture Profile 全码表、`0xFFFFC002` 三档解析、α6700 `0x9209` 差分探测方法论；已在本文件事实条目 1–20、26–29 与 `04-reference-code-map.md` §1.3 留痕。
3. **旁路/机身侧**（ACL `phonelink/API.md`、ALS `CHANGELOG.md`）：BLE `CC02`/`CC06`/`CC07`、DLNA 64321 原厂流程、NFC WSC、5GHz、`CHANGE_NETWORK_STATE` 权限坑；非 PTP/IP 码表，但连接层可用。

**定量核对**：`ptpip_enums.json` 的 139 个属性码（含 120 个 `0xD2xx`）与本仓库 `device_property_code.dart` **139/139 完全一致**；`docs/spec/` 已列全 16 个 `0x92xx` SDIO 操作、4 个 `0x923x`、31 控制码、26 事件码表。代码层只实现子集：`packets.dart` 25 常量（8 个 `0x92xx`、4 控制码）、`event_channel.dart` 11 事件码。故缺口是「有依据、未实现/未实测」，不是「没资料」。完整文件级索引、覆盖率对比与 7 项可补清单见 **`devdocs/design/05-reference-protocol-inventory.md`**。

**红线复核**：A 档仅取 `docs/` 规格与枚举数值，`decompiled/` 等反编译产物不入库；B/C 档 GPL-3.0 只借协议事实不拷贝源码；非 A7C 实测（多为 α6700）一律标「待实测」。

## 连接体验重设计的定向检索（2026-12-31 11:42，实施前留痕）

实施 `design/05-connection-experience-redesign.md` 前按 §5 步骤 2 检索参考项目，只借**事实与思路**，不拷代码（GPL-3.0 与本项目 Apache-2.0 不兼容）：

| 来源 | 结论 | 可借鉴 |
|---|---|---|
| ALS `MainActivity.java:480–492` | `onUnavailable` 归因为「密码不对 / 热点未启动 / **你取消了授权提示**」三选一；5 GHz 失败回退时不限频段重试 | 是（失败分流文案依据 → 本项目 `auth_failed` 与「去点确认框」两条路径） |
| SC `docs/ARCHITECTURE.md:110` | 加密存密码，读到 legacy plaintext 自动升级 | 是（旧键迁移是成熟做法 → `suggestion_*` → `wifi_password:<ssid>`） |
| SC `CameraConnectionController.kt` | 无超时 `requestNetwork` + cancellation 注销 | 是（与现有无超时重载一致；本轮只在切到别的 SSID 时才注销旧请求） |
| 其余参考项目 | 未命中「一键连接 UI 整合」现成方案 | 否 |

**留痕说明**：以上结论与 `design/05` §12 一致；本轮实现未引入任何参考项目代码、注释或资源。协议事实本轮未新增，故未新增「事实条目」行。

## 路 3「不弹框恢复」的定向检索（2026-12-31 19:50，实施前留痕）

按 §5 步骤 2 检索参考项目与协议事实库，只借**事实与思路**，不拷代码（GPL-3.0 与本项目 Apache-2.0 不兼容）：

| 来源 | 结论 | 可借鉴 |
|---|---|---|
| ALS `MainActivity.java:615–676` | `ACTION_WIFI_ADD_NETWORKS` 一次性登记（API 29+ 传 `WifiNetworkSuggestion` 列表 + `startActivityForResult`）；Android 7–9 用 `addNetwork` + `enableNetwork(netId, true)` + `reconnect()` 静默回连；`onLost`（:492–497）只清 `cameraNetwork`，**不重抢** | 是（「系统登记 + 已存网络静默回连」思路；掉线不主动弹框） |
| SC `CameraConnectionController.kt:553–604` | 无超时 `requestNetwork`、取消时注销 callback；`onLost` 走 `stopAllCameraConnections()` 不重抢；`WifiPtpConfig.socketFactory = network.socketFactory`（:242 / :548）把 PTP 会话绑定到相机网络 | 是（与本项目 `bindProcessToNetwork` 的进程级绑定等价，故无需再逐个 `bindSocket`） |
| SC `reconnectSavedCamera()`（:212） | BLE 侧按已保存地址重连，与 Wi-Fi 无关 | 否 |
| 协议事实库 `INDEX.md`、`docs/09-connection-layer.md` §3 | 只有连接层与长连复测事实，无「分级恢复 / 避免确认框」方案 | 否 |
| `sevensee` / `phonekit` / `imedecode` | 未命中 Wi-Fi 恢复策略相关经验 | 否 |

**留痕说明**：本轮实现未引入任何参考项目代码、注释或资源。「连上后静默 `addNetworkSuggestions` 登记候选 + 掉线后分级恢复」是本项目基于 Android SDK 的新设计；参考项目只提供「一次性登记 + 已存网络回连 + `onLost` 不弹框」的思路。荣耀 Android 12 上 `addNetworkSuggestions` 是否真能让系统自动回连、`enableNetwork` 是否可用，均标 **C 待实测**，见 `design/05` §14。

## FAQ 页面 / 帮助引导的定向检索（2026-12-31 23:34，实施前留痕）

按 §5 步骤 2 检索 6 处参考项目与协议事实库，只借**形式与思路**，不拷代码/文案/资源：

| 来源 | 结论 | 可借鉴 |
|---|---|---|
| `phonekit`（UI 基座） | 未命中 FAQ / 帮助页组件 | 否；仍复用 `ThemedAppBar` / `L10n` / 主题 |
| `SonyCompanion` | 未命中（关键词只命中字体等二进制文件） | 否 |
| `a7c-lut-studio` | `README.md` / `AI_DEPLOY.md` 有安装说明文字，非 App 内帮助页 | 仅形式参考：分步组织的说明结构 |
| `sevensee` | `docs/INSTALL_GUIDE.md` + `docs/guide-images/09-android-wifi-device.png` 图文安装引导 | **形式可参考**：分步图文引导的结构；许可未核实，不引用代码/文案/图片 |
| `imedecode/docs`、协议事实库 `G:\git\sony-camera-protocol` | 未命中帮助页/教程实现 | 否；教程的 ROM 结论来自本仓库真机日志，不来自协议资料 |
| `a7c_custom_lut` | 未命中 | 否 |

**留痕说明**：**已检索 6 处，无「App 内 FAQ 页面」实现经验**；`design/06` §2 与本表同源。教程正文全部依据 `PROGRESS.md` §7 的真机日志与 `design/05` 既有结论，未引入任何参考项目的代码、注释、文案或资源。

## 设置页 / 主题切换的定向检索（2026-12-31 23:43，实施前留痕）

按 §5 步骤 2 检索设置页与主题切换的现成能力：

| 来源 | 结论 | 可借鉴 |
|---|---|---|
| `phonekit`（UI 基座，可依赖） | `src/widgets/theme_picker.dart` 的 `pickTheme()` + `src/theme/theme_controller.dart` 的 `ThemeController.apply()` + `AppTheme.presets`（6 个配色：工程蓝 / 红橙商务 / 知性紫 / 青绿暖白 / 赭褐金 / 酒红正式） | **是（事实与能力）**：复用 `AppTheme.presets` 与 `ThemeController`；但 `_ThemeDots` 把 63px 圆点塞进 58px `SizedBox`，widget test 中打开抛 6 个 RenderFlex 溢出异常，故**不调用** `pickTheme`，改自绘无圆点选择器，不动基座 |
| `SonyCompanion` / `a7c-lut-studio` / `sevensee` / `imedecode/docs` / `a7c_custom_lut` | 无 App 内设置页与本 App 形态相符的实现（ALS 的 `app.js` 属 Web UI 主题代码，GPL-3.0 且不适用于 Flutter） | 否 |

**留痕说明**：本轮只复用 UI 基座的公开主题事实与控制器，未拷贝其 `theme_picker.dart` 代码文本，未修改 `phonekit`；缺陷与绕开方案记入 `design/06` §3.4 / §6.3。设置页的「忘记相机密码」用回调注入，未引入 features 间业务依赖。

## 菜单顺序调整的定向检索（2026-12-31 23:56，实施前留痕）

按 §5 步骤 2 检索「菜单项排序」是否有参考项目经验：6 处参考项目（phonekit / SonyCompanion / a7c-lut-studio / sevensee / imedecode/docs / a7c_custom_lut）**均无与本 App `PopupMenuButton` 三项排序相关的实现或约定**，属纯 UI 排序微调，无经验可借鉴。

**留痕说明**：本轮只调整 `connect_page.dart` 中 `itemBuilder` 的列表顺序，未引入任何参考项目代码、注释或资源；顺序依据为用户本次明确指定（D36）。

## 底部导航壳的定向检索（2027-01-01 00:50，实施前留痕）

按 §5 步骤 2 检索「底部导航 / 根导航壳」是否已有现成做法，只借**结构思路**，不拷代码：

| 来源 | 结论 | 可借鉴 |
|---|---|---|
| `phonekit`（UI 基座，可依赖） | `lib/src/widgets/` 只有 `themed_app_bar.dart` / `theme_picker.dart` / `swipe_reveal_card.dart` / `surface_card.dart` / `section_label.dart` / `export_sheet.dart` / `empty_state.dart` / `confirm_dialog.dart`，**无底部导航组件** | 否；故用 Flutter SDK 内置的 `NavigationBar`（Material 3），**不动基座、不加第三方依赖** |
| `SonyCompanion`（GPL-3.0，只读） | `app/src/main/kotlin/com/sonycompanion/app/navigation/SonyCompanionRoot.kt`：根导航壳，用 `selectedTab by rememberSaveable` 记栏目；`RootNavigationChrome.kt`：底部 chrome 用 `navigationBarsPadding()`，并把 `SnackbarHost` 挂在壳上 | **思路可借鉴**：①「壳级提示宿主」——提示永远落在可见的壳上（本项目据此把三个页面的 `Scaffold` 收归壳，见 `design/08` §2.4）；②底栏按系统导航条做内边距。GPL-3.0 源码**未抄任何代码/命名/资源** |
| `a7c-lut-studio` | 仅命中系统导航栏配色（`window.setNavigationBarColor`、`android:windowLightNavigationBar`），无 App 内底栏 | 否 |
| `sevensee` / `a7c_custom_lut` | 无命中 | 否 |
| `imedecode`（只读） | 命中的全是 Material Components 组件库源码（`BottomNavigationView` / `NavigationBarView` 等），且属反编译产物 | 否（clean-room 红线，不使用） |

**留痕说明**：本轮只复用「根导航壳 + 壳级提示宿主」这一**结构思路**，并用本仓库自己的代码实现（见 `design/08-bottom-navigation-shell.md`），未引入任何参考项目的代码、注释、文案或资源；底栏组件用 Flutter SDK 内置的 `NavigationBar`，未新增第三方依赖。

## 系统确认框被取消时的处理 检索（2027-01-01 01:05，实施前留痕）

按 §5 步骤 2 检索「用户取消 Android Wi-Fi 确认框」在参考项目里的处理方式：

| 来源 | 结论 | 可借鉴 |
|---|---|---|
| `SonyCompanion`（GPL-3.0，只读） | `app/src/main/kotlin/com/sonycompanion/app/viewmodel/CameraConnectionController.kt:553-604` `requestWifiDirectNetwork()`：同样是 `WifiNetworkSpecifier` + `requestNetwork`，靠 `NetworkCallback.onUnavailable()` 判失败，外层 `withTimeoutOrNull(20_000L)` 兜底；**没有「用户关掉确认框」的识别** | **事实可借鉴**：①它的 20 s 上限 + `onUnavailable()`/超时兜底与我们同构；②**它同样识别不了「用户取消」**，只能等超时。本轮改用**应用生命周期**识别（确认框跑在 Settings 里，关掉它我们就回前台）+ 当前 SSID 复查，属本项目**自研**，未抄其代码 |
| `a7c-lut-studio` | 命中的是 Web UI 的 `camera_link.js` 与 `MainActivity.java` 里的 specifier 调用，没有「取消确认框」的判定 | 否 |
| `sevensee` / `a7c_custom_lut` / `phonekit` | 无命中 | 否 |
| `imedecode`（只读） | 仅命中 Material 组件库源码 | 否（clean-room 红线） |

**留痕说明**：参考项目证实「只能靠 `onUnavailable()` + 超时兜底」是同类实现的普遍做法，但它们同样没有识别用户取消的手段；本项目用**应用生命周期 + 当前 SSID 复查**做了快速失败，是本项目自研，未引入任何参考项目的代码、注释或资源。

## 拍照出错的定向检索（2027-01-01 02:00，实施前留痕）

按 §5 步骤 2 检索「S1/S2 回 0x2001 但不出片 / 拍摄期间命令通道争用 / 出片确认」：

| 来源 | 结论 | 核实状态 | 可借鉴 |
|---|---|---|---|
| 协议事实库 `G:\git\sony-camera-protocol\docs\06-controls-and-shooting.md` §4.3、§5；`docs\02-handshake-and-session.md` §4.1 | 「不出片」5 项协议侧检查项（内容传送模式、`0xD215` bit15、迟到 tid、取景轮询争用、`0x920C` 已证伪非根因）；A7C 2.03 实测初始化首条为 `OpenSession(1)`；拍摄整体应有 30s 总超时 | A（本机 2.03）+ B/C | **是（协议事实与检查清单）**；`RequestOneShooting(0xD2C7)` 发送值仍标「待实测」 |
| `G:\git\imedecode\docs\PTP_IP_PROTOCOL.md:307,331`、`CODE_DESIGN.md:449`（只读规格） | PostView 由 `0xD215` bit15 事件驱动 → `GetObjectInfo(0xFFFFC001)` → `GetPartialObject` → `FreeObjectHandle` | B / 官方请求级事实 | **是（出片判定事实）**，不抄源码 |
| `G:\git\SonyCompanion\core\ptp\src\main\kotlin\com\sonycompanion\core\ptp\SonyRemoteSession.kt:84,284-295,374-397`（GPL-3.0，只读） | 取景与 `0x9205`/`0x9207` 控制命令共用「one dedicated thread to prevent PTP transaction collisions」；S1 合焦门控与异常路径总释放 S1 | C（第三方，非 A7C） | **只借工程思路**（命令通道排他），未抄代码/注释/命名 |
| `a7c-lut-studio`、`a7c_custom_lut`、`imedecode/docs/CODE_DESIGN.md` | 无 A7C 侧出片确认的新事实（`CODE_DESIGN.md:449` 与规格一致） | — | 否 |

**留痕说明**：协议事实库与官方规格确认「用 `0xD215`/`0xD249` 相机侧状态而非 `0x2001` 判定出片」「A7C 会话基线为 `OpenSession(1)`」；参考项目印证命令通道排他思路（见 `design/09` §2、§4）。未引入任何 GPL-3.0 或反编译产物，未新增第三方依赖。

## 相机连接设置页与顶栏状态灯的定向检索（2027-01-01 02:40，实施前留痕）

按 §5 步骤 2 检索「左上 logo + 红/绿灯连接状态芯片 + 点击换 Wi-Fi」：

| 来源 | 结论 | 可借鉴 |
|---|---|---|
| `phonekit`（UI 基座，可依赖） | `lib/src/widgets/themed_app_bar.dart` 仅提供 `title`（固定 `String`，跑马灯）、`centerTitle`、`titleSpacing`、`actions`；**无 `leading` / 自定义 title widget**；`SurfaceCard` / `L10n.tr` / `context.palette` 可用 | **能力事实**：无法用现有参数把「50ni + 状态灯」放左上且紧邻，故壳级自绘顶栏只复用其 `context.palette` 配色，不改基座（守 §2.2 红线） |
| `SonyCompanion`（GPL-3.0，只读） | 未命中顶栏红/绿灯或点击换 Wi-Fi 状态组件；仅命中 D39 已留痕的根导航壳 | 只借「壳级共享 chrome」思路，未抄源码/命名/资源 |
| 本仓库既有决策 | D39（`design/08`）唯一 `Scaffold` 在 `HomeShell`、连接栏常驻；D37/D40 `ConnectionController` 已记住相机 SSID 与密码、一次点按可直连且关框快速失败 | **直接复用**，不重造连接流程 |
| `a7c-lut-studio` / `a7c_custom_lut` / `sevensee` / `imedecode`（只读） | 无与本 App 顶栏状态芯片相关的实现经验 | 否 |

**留痕说明**：已检索上述 6 处，**无「顶栏红/绿灯 + 点击换 Wi-Fi」现成组件经验**；状态灯显示的用户备注名是日后手机端手工输入的功能，明确不读取相机 `DeviceInfo.model`（用户 D42 澄清）。未引入任何第三方依赖或 GPL/反编译产物，详见 `design/10`。
