# 03 · 外部参考项目笔记（来源与核实状态）

> 状态：调研记录（2026-12-29）
> 用途：满足 `AGENTS.md`「新增任何协议知识，必须能说出依据」的留痕。对外评估见 [`docs/REFERENCE_PROJECTS.md`](../../docs/REFERENCE_PROJECTS.md)；此处只记「哪条事实来自哪里、核实到什么程度、对本项目什么影响」。
> 来源为公开 GitHub 仓库（SC/ACL/ALS 为 GPL-3.0；SSE 无源码、无许可证，仅公开文档），**只取协议事实、产品自述与思路，不拷代码/截图**；本地只读副本：`/media/edo/data/git/{SonyCompanion,a7c_custom_lut,a7c-lut-studio,sevensee}/`（`git clone --depth 1` 浅克隆，参考用，不入本仓库）；调研期间的临时副本仍在 `/tmp/ref-projects/`。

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
| 17 | 5GHz 优先：API 34+ `setPreferredChannelsFrequenciesMhz`，API 31–33 `setBand(5G)` 后约 15s 回退；需 `CHANGE_NETWORK_STATE`、`is5GHzBandSupported()`；`Network.openConnection` | ALS `MainActivity.java`、`AI_DEPLOY.md` | ALS 实测；**A7C 是否支持 5GHz 热点未确认** | M2 吸收 API 用法，不假定 A7C 支持 5GHz |
| 18 | 下载/缓存/落盘：4MB 分片、`GetPartialObject` 512KB 头取 EXIF（TIFF 兜底）、缩略图只取可视区、内存/磁盘 LRU、流式 + `IS_PENDING` 写相册、SAF 截断模式写 | SC `MediaDownloadRunner.kt`、`MediaThumbnailCache.kt`、`MediaStoreSaver.kt` 等 | 6700 实测 | M5 工程参考 |
| 19 | 模组侧 7790 HTTP 安全：静态 token、5 次失败冷却 10s、64KB 体上限、空闲 10 分钟超时 | ACL `API.md`、`phonelink/README` | 模组实测 | 未来若做本地 HTTP 服务参考 |
| 20 | 上游许可：ALS `NOTICE.md` 指出 DLNA 流程与扫码规则另参考 `kalicyh/ImagingEdge-Next`（MIT） | ALS `NOTICE.md` | 文档声明 | 若细读 DLNA 协议，优先看 MIT 项目 |
| 21 | SevenSee 为 A7C「机内服务 + 配套 App」：机内服务经 USB 服务模式安装（下载器自动校验型号与固件指纹），安装需固件 **2.00**（初代 ILCE-7C），设第 7 页触控菜单；提供卸载与 SD 根目录 `SEVENSEE.OFF`/`SEVENSEE.DISABLE` 紧急旁路；SD 卡照片/视频声明只读；OTA 包 `.svsota` 校验签名 | SSE `README.md`、`docs/INSTALL_GUIDE.md`（v0.5.0-beta.2） | 第三方自述，未复核；仓库无源码/无许可证 | 机内服务/固件改造路线：**不采用**（超纯客户端路线） |
| 22 | 配对入口：机内第 7 页「配对新设备」；App 支持蓝牙附近发现 + 6 位数字验证码 / 扫配对二维码 / 同局域网 IP 配对；安装器可自动完成配对 | SSE `docs/INSTALL_GUIDE.md` §五 | 第三方自述 | 仅 M2 交互参考；本项目 PTP 是 GUID 绑定且 2.03 免配对，不照搬 |
| 23 | Wi-Fi 配置：App 经蓝牙扫描并下发路由器密码（免相机屏输入），支持连手机热点 | SSE `docs/INSTALL_GUIDE.md` §五 | 第三方自述，依赖其机内服务 | 本项目无 BLE 配网能力（A7C 无 `CC08`），仅记录 |
| 24 | 速度自述：5 GHz Wi-Fi 下传视频约 ~4.8 MB/s，2.4 GHz 约 ~1 MB/s（快 3–5 倍） | SSE `docs/INSTALL_GUIDE.md` §五、§七 | 第三方自述，未复核；场景为相机作 STA 接入 5 GHz 路由器/手机热点且依赖机内服务 | 与「原厂 P2P 热点是否 5 GHz」区分；`A7C_CAPABILITY.md` §5 第 8 条仍待实测 |
| 25 | 一键反馈：整理本地脱敏诊断信息（不含 Wi-Fi 密码/配对密钥）跳转 Discord/GitHub | SSE `docs/INSTALL_GUIDE.md` §七 | 第三方自述 | 与本项目「脱敏诊断包」方向一致 |

## 不采用

- 机身模组、固件内存补丁、固件符号/偏移、第三方固件运行库（ACL/ALS 的 `camera-module`、`PATCH_PATH.md` 细节）——超出「纯客户端、不碰固件」路线，且触及 clean-room 红线，不转录、不实现。
- 任何 GPL-3.0 源码、注释、命名、资源文件。
