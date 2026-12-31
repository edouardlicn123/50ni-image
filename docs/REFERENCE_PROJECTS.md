# 参考项目与相关资料

> 状态：调研记录 v1（2026-12-29）
> 范围：与本项目（50ni-image，Apache-2.0）主题相近的公开项目。**只借思路、协议事实与工程经验，不拷贝代码**——前三个项目均为 GPL-3.0，与本项目许可证不兼容；sevensee 仓库无源码、无许可证（仅公开文档）。均与 Sony 官方无关。
> 相关文档：[A7C_CAPABILITY.md](A7C_CAPABILITY.md)、[../devdocs/PROGRESS.md](../devdocs/PROGRESS.md)；**协议规格已迁出**至 `G:\git\sony-camera-protocol`（先读其 `INDEX.md`，见 [../AGENTS.md](../AGENTS.md) §7.3）；逐文件行号级代码地图见 [../devdocs/design/04-reference-code-map.md](../devdocs/design/04-reference-code-map.md)（内部文档，只读检查浅克隆）

## 0. 总览

| 项目 | 链接 | 许可证 | 定位 | 对 50ni-image 的相关度 |
|---|---|---|---|---|
| **Zephyr73/SonyCompanion** | <https://github.com/Zephyr73/SonyCompanion> | GPL-3.0 | Android（Kotlin + Compose）Sony 相机遥控/传图客户端，在 ILCE-6700 等多机型上深度实测；文档详实（协议/硬件、架构、测试） | **高**：同为「手机直连相机的第三方客户端」，协议与工程经验可直接对照 |
| **edwardvon/a7c_custom_lut** | <https://github.com/edwardvon/a7c_custom_lut>（重点文档：[phonelink/IMPLEMENTATION.md](https://github.com/edwardvon/a7c_custom_lut/blob/main/src/mods/phonelink/IMPLEMENTATION.md)） | GPL-3.0 | A7C（固件 2.02）机身侧扩展模组生态：机内 LUT、Wi-Fi 管理、手机直连、DLNA RAW、7790 网页管理 | **中**：路线正交（机身模组 vs 纯客户端），胜在对 A7C 的 BLE/DLNA 行为有实测，提供背景与边界认知 |
| **chanhf/a7c-lut-studio**（索创） | <https://github.com/chanhf/a7c-lut-studio> | GPL-3.0 | A7C（固件 2.03）机身模组 + Android App（WebView 壳 + HTML5）：DLNA 64321 传图、LUT 管理、NFC/扫码/蓝牙唤醒 | **中**：同为 A7C 2.03 实测，DLNA 64321 流程、连接方式（扫码/NFC/5GHz）可作 M2/M5 参考 |
| **ProductivityToys/sevensee**（SevenSee） | <https://github.com/ProductivityToys/sevensee> | 未声明（仓库仅文档与 Release，**闭源**） | A7C（固件 2.00）「机内扩展 + 配套 App」：机内服务（第 7 页触控菜单）+ iOS/Android/桌面 App，配对、Wi-Fi 配置、OTA | **低**：同赛道产品，但机内服务路线不可用；仅产品/交互与 5 GHz 速度自述可参考 |

> 附：a7c-lut-studio 的 `NOTICE.md` 提到其 DLNA 流程与扫码解析参考了 **kalicyh/ImagingEdge-Next**（MIT）。就许可兼容性而言，若后续要细读 DLNA 传图流程，优先看该 MIT 项目比看 GPL 项目更省事（但同样只取协议事实）。

---

## 1. Zephyr73/SonyCompanion

### 1.1 是什么

- Kotlin + Jetpack Compose 的 Android 客户端；多模块：`:app`、`core/model`、`core/database`、`core/ptp`、`core/ble` 等；Kotlin 源码约 120 个文件（协议层 `core/ptp` 约 25 个文件）。
- **作者**：Zephyr（GitHub `Zephyr73`）。README 中致谢/推荐：**Vereș Deni-Alex**（<https://www.veresdenialex.com/>，Sony Film Simulation 博主；SonyCompanion 不内置第三方配方，仅推荐其站点）；第三方库（Kotlin/AndroidX/ZXing/JSch、Inter/JetBrains Mono 字体等）见其 `THIRD_PARTY_NOTICES.md`。
- 仓库带 `docs/PROTOCOLS_AND_HARDWARE.md`（协议与硬件实测笔记）、`docs/ARCHITECTURE.md`、`AGENTS.md` 等，**实测记录写得像本项目的 `docs/spec/`**，适合对照。
- 在 ILCE-6700 上做了大量真机验证；也能连其他机型（靠能力探测）。作者与 Sony 无关。

### 1.2 对 50ni-image 最有价值的协议事实（均为其公开记录/代码中的常量与流程）

1. **非阻塞远程传输（RemoteTransfer）`0x923B`–`0x923E`** —— 本项目最值得跟进的一条：
   - `0x923B` GetCapturedDateList：参数 `[slot]`，返回 `i32 count + i64 UTC ms[]` 时间戳列表（双卡槽 slot 1/2）。
   - `0x923C` GetContentsInfoList：参数 `[afterLo, afterHi, 100, slot, 0]`，返回 `0x90` 字节头 + `u32 contentCount` + 每条目固定头（含 shot mark 数、文件数）+ 每文件（`fileId u16`、路径、格式、大小 `u64`、32 字节 UMID、图像/视频/音频参数）；跳过 XML 边车。
   - `0x923D` GetContentsData：参数 `[contentId, fileParam, offLo, offHi, sizeOrEndBit]`，4 MB 分片流式读取，**最后一片**把大小与 `1<<31` 相或。
   - `0x923E` GetContentsCompressedData：参数 `[contentId, (slot<<24)|fileId, type]`，`type=1` 缩略图、`type=2` 约 1616×1080 大图预览。
   - **能力判定**：`GetDeviceInfo.operationsSupported` 同时含这 4 个操作码即支持；支持时走 `SDIO_Connect(1/2)` → `GetExtDeviceInfo` → `SDIO_Connect(3)`，**不发 `0x9212`**，相机保持可拍摄。
   - 对照本项目的现状：`0x9212`（ContentsTransfer）会**锁住相机**（屏幕提示导入中、快门不可用），且本项目真机实验里 `0x9212` 被接受但 `GetStorageIDs/GetObjectHandles` 仍返回 `0x2013 StoreNotAvailable`（见 `devdocs/HANDOFF.md` §3）。若 A7C 支持 RemoteTransfer，则「浏览卡内 + 同时可拍摄」这一矛盾（`A7C_CAPABILITY.md` §2）可能被绕开。**A7C 是否支持待核实**（见 §5）。
2. **`0x9212` 的副作用**：会切到旧式内容传输模式并锁机，新机型上他们已改为优先 RemoteTransfer，仅在 legacy 路径使用。
3. **Wi-Fi PTP/IP 只允许一个活动会话**：第二个连接会握手失败（InitCommand 失败 type=5）。他们的架构用单线程 `MediaSessionActor` 串行调度所有 PTP 操作（三级优先级：即时任务 → 可视区缩略图 → 后台目录分页），跨功能共用同一 PTP 槽位。→ 对 M2/M5 的并发模型有直接参考价值。
4. **LiveView 单帧解析（`GetObject 0xFFFFC002`）的宽松兜底**：先看是否以 JPEG SOI `FF D8 FF` 开头；否则按 `u32 jpegOffset + u32 jpegSize` 解析；再不行就扫描 SOI/EOI 兜底。另：取景前若 `0xD221 LiveViewStatus` 可写且为 0 则写 1；事件 `0xC203` 等触发属性刷新，空闲轮询可降到秒级。→ 对 M3 取景健壮性有参考价值（与本项目 `docs/spec/07` §1.2 的 16 字节头结构可并存）。
5. **`0x9209` 属性数据集的「二级枚举列表」**：`formFlag == 2` 后若紧跟的 `u16 < 0x0200`（属性码都在 `0x5xxx`/`0xDxxx`），则后面还有第二组「当前启用选项」枚举，应优先采用。→ 本项目 `property_codec.dart` 目前按单组枚举解析；A7C 实测 97 条 `FormFlag` 只出现 0/1/2 且解析到末尾无剩余，暂未遇到，但实现多机型时应支持。
6. **属性写入时序**：写属性走 `0x9205`（参数 `[propCode]` + 按数据类型编码的 DataOut）；写后常需延迟再读回（示例：某些属性写后约 80 ms 再读 `0x9209`，连续参数写入间隔约 25 ms）。→ 对 M4 参数调整有参考。
7. **模式判定 `0x500E ExposureProgram`**：用低 16 位判定（Movie 档 `0x78051`–`0x78054`、S&Q `0x98059`、Auto `0x8000/0x8001/0x8054/0x8059`、SCN 低 16 位 `0x8010..0x801F`/`0x0007` 等）；切到视频模式的候选值优先 `0x8053` 再 `0x8050`。→ **本项目录像键实验不生效可能与此有关**（见 §5）。
8. **属性码因机型而异**：在 ILCE-6700 上 `0xD21D` 是 Drive Mode、`0xD21F` 是 Recording State（`1=idle, 2=recording` 或老式 `0/1`）；而 A7C 真机 dump 里 `0xD21D` 是 Movie Recording State（`Range 0..2`，`DispOnly`）、`0xD21F` 是 FELock 指示。→ **属性语义必须按机型/实测，不可跨机型套用**。
9. **发现（Discovery）流程**：先试固定网关 `192.168.122.1` 的 15740/22；再发 SSDP M-SEARCH（`urn:schemas-sony-com:service:ScalarWebAPI:1`、`upnp:rootdevice`，239.255.255.250:1900）；再并发扫本地 `/24`（跳过 VPN/蜂窝等接口，接口优先级 `ap/swlan > wlan`）。判定「像 Sony 相机」：15740 开，或 22 开且 SSH banner 不是 OpenSSH/dropbear（后者是新机型的访问鉴权 SSH 特性，A7C 无）。→ M2 自动发现可参考（本项目 `docs/spec/01` 的 64321 `DigitalImagingDesc.xml` 更贴近 A7C，二者可互补）。
10. **Android 网络绑定**：用 `WifiNetworkSpecifier`（SSID + WPA2 密码）+ `NetworkRequest`（移除 `NET_CAPABILITY_INTERNET`）选网；**所有到 `192.168.122.1` 的 Socket 必须走该 `Network` 的 `socketFactory`**，否则流量会走蜂窝网。→ M2 的关键实现细节。
11. **二维码解析**：支持 Sony 自定义 `W01:S:<ssid>;P:<pw>;C:<model>;M:<mac>;`（补全 `DIRECT-` 与 `:<model>` 后缀）与标准 `WIFI:S:...;T:WPA;P:...;;`（支持 `\;`、`\:` 转义）。→ M2 扫码连接参考。
12. **BLE 服务 `8000CC00`**：特征 `0xCC05/0xCC01/0xCC02`（通知/控制）、`0xCC06` SSID、`0xCC07` 密码、`0xCC08` Wi-Fi 开、`0xCC09` 状态、`0xCC0A/0xCC0B` 固件/型号、`0xCC0C` BSSID；凭据字符串常带 3 字节前缀。→ 新机型可用 BLE 唤起并读热点凭据；**A7C 无 `CC08`**（见 §2），本项目 V1 不依赖 BLE。
13. **下载与媒体工程**：4 MB 分片、末片置 `1<<31`；缩略图内存/磁盘 LRU 缓存（只取可视区）；写系统相册用流式 + `IS_PENDING` 占位，避免临时文件；`GetPartialObject` 取 512 KB 头解析 EXIF（TIFF 兜底解析器）；SAF 写文件用截断模式；USB 传输的 ZLP 重试等。→ M5 下载/缩略图/相册落盘可直接借鉴工程做法。

### 1.3 不宜照搬的部分

- 一切 Kotlin 代码（GPL-3.0，且本仓库协议层是纯 Dart、无第三方依赖）。
- 其针对其他机型（6700 等）的型号判定、Access Authen. SSH 端口转发、USB 专有细节——A7C 无此特性（本项目 `docs/A7C_CAPABILITY.md` §1.1 已实测无 `X_SSH_Support`）。
- 其 `0xD21D/0xD21F/0xD201` 等属性码定义——与 A7C 不一致（见 §1.2 第 8 条）。

---

## 2. edwardvon/a7c_custom_lut（含 `phonelink` 路线文档）

### 2.1 是什么

- 针对 **A7C 固件 2.02** 的机身侧「扩展模块（SMOD v2）」生态：`LUTSEL`/`LUTMGR`/`LCDCAL`/`PHONELINK` 等模组，提供机内 LUT、Wi-Fi 管理、手机直连（BLE 触发打开原厂「发送到智能手机」并起热点）、DLNA RAW 导出与 7790 网页管理。
- `src/mods/phonelink/IMPLEMENTATION.md` 详述「BLE 写入触发开机热点 → 原厂视图 → DLNA RAW 运行时补丁 → 7790 HTTP 管理」的完整实现路径；`API.md` 给出对外接口（BLE 凭据格式、7790 API、错误码）。
- 通过改写相机进程内存、预加载入口与 SD 卡载荷实现，不刷固件，但**属于固件级改造**。
- **作者**：edwardvon（另有 `edwardvon/a7c_lut_studio` 及相关仓库）。README「致谢与许可」：**dino2048**（`ZV-E10-Custom-LUT`，架构与容器格式）、**751K**（`sony-look-bridge`，色彩科学与目标源）、**ma1co**（`Sony-PMCA-RE`，USB 服务模式协议参考）；默认滤镜为项目内离线拟合（参考 Sony Creative Look / 富士 sRGB / 理光 GR III DCP，商标归各自权利人）。

### 2.2 对本项目有用的背景认知（不采用其实现）

1. **A7C 2.02 的 BLE GATT `8000CC00` 缺少新机型特征**（无 `0xCC08`、`0xCC03`、`0xCC09`、`0xCC0A/0xCC0B`、`0xCC0C`），写 `0xCC02` 返回 GATT 错误 `0x90`；因此 **A7C 无法靠纯客户端 BLE 唤起相机热点**（新机型的「手机 BLE 唤醒相机开热点」对 A7C 不可用），除非机身侧另装模组。→ 本项目连接引导应明确：A7C 需用户在相机上手动进入「使用智能手机控制 / 发送到智能手机」后再连热点（或用 NFC/扫码辅助入网，见 §3）。
2. **原厂 DLNA 只暴露 `.JPG`**：直接取 `/ORG_<name>.ARW` 会得到 404；模组是在运行时把固件的 RAW 分派改走照片处理分支，才让 `.ARW` 返回 200 且内容类型仍标 `image/jpeg`（客户端按扩展名/魔数判断）。→ 反过来说明：**不装模组时 A7C 的 DLNA 拿不到 RAW**；本项目 V1 的 RAW 只能走 PC Remote 或 USB MTP（与 `A7C_CAPABILITY.md` §2 一致）。
3. **7790 HTTP 管理服务的安全设计**：非阻塞状态机；`X-Cam-Token` 静态口令（6 位，存于 SD）；连续 5 次失败冷却 10 s；请求体上限 64 KB；空闲 10 分钟超时；会话随原厂视图退出而结束。→ 若本项目将来做机内/局域网诊断服务，这套限流与超时策略可借鉴。
4. **「假成功」防护**：模组启动后不立刻报成功，而是等原厂视图仍在、内部标志置位、补丁生效才进服务态；超时回滚并提示。→ 与本项目「实测才写通过」的约定一致，可写入 M2 连接状态机的设计参考。
5. **A7C 的实际互斥关系**：进入「发送到智能手机」会断开相机原有 Wi-Fi STA 并切热点；手机连上热点后同一 `192.168.122.1` 上同时跑传图（64321/60151）与管理页（7790）；退出后热点关闭、相机重新连回原保存的 Wi-Fi。→ 解释了 A7C 连接模式的切换代价，M2 连接页的状态提示可参考。

### 2.3 不采用 / 红线

- 本项目**不做机身模组、不做固件内存补丁、不修改相机任何系统文件、不使用任何固件地址/偏移/内部符号**；这些内容不转录、不进本仓库（与 `AGENTS.md` clean-room 红线一致）。
- 不依赖「装模组」才能实现的功能作为 V1 前提；相关能力只作为「若用户已自行安装第三方模组则可能可用」的背景认知。

---

## 3. chanhf/a7c-lut-studio（索创）

### 3.1 是什么

- 面向 **A7C 固件 2.03** 的整套工具：`camera-module/`（SMOD v2 模组 `导图与LUT.mod`：DLNA RAW + 7790 网页管理 + PHONELINK 蓝牙唤醒）与 `android-app/`（WebView 壳 + 本地 HTML5/JS：DLNA 64321 传图、相册预览、LUT 管理/滤镜预览、NFC/扫码/蓝牙唤醒连接）。
- 文档完整：`README.md`、`AI_DEPLOY.md`（部署与验收/回滚）、`NOTICE.md`（上游与许可，含 `ImagingEdge-Next` MIT 线索）。
- **作者**：Evan（`chanhf`）。README「上游致谢」：**edwardvon**（`a7c_custom_lut` 与 `a7c_lut_studio`；phonelink 路线 B）、**kalicyh**（`ImagingEdge-Next`，MIT，DLNA 协议流程与扫码解析）、**Zephyr73**（`SonyCompanion`，Sony BLE `8000CC00` 特征/协议流程）、**nolan2628**（`ZVE10-Plugin`，GPL-3.0）、**HYPOXIC**（《Sony Camera BLE Control Protocol》技术文章）、**王总、郑星星儿、cmsang 以及 a7c 交流群开发者们**；`chanhf` 的 `zvlook-curves`、`zvc-lut-library` 为作者自有项目。其 `NOTICE.md` 另一并致谢 A7C 社区项目：`chanhf/sony-a7c-playback-focus-2.03`、`chanhf/sony-a7c-dualhud-2.03`、`yyffqq261020-yu/sony-a7c-fw203-adapter`、`zxc8023xiao-cell/a7c-look-focus-dualexp`。

### 3.2 对 50ni-image 有用的实测事实（A7C 2.03）

1. **DLNA 64321 传图流程**（只读浏览/下载的另一种通道）：
   - 流程：`DmsDescPush.xml` → SOAP `X_TransferStart` → `X_GetPushRoot` → `ContentDirectory Browse` 递归日期目录 → 取图；结束发 `X_TransferEnd`。
   - A7C 2.03 的 `XPlsDesc.xml` 只有 `X_TransferStart / X_TransferEnd / X_GetPushRoot`，**没有** `X_GetContentList`。
   - **`Browse` 的 `SortCriteria` 必须为空**，非空在 A7C 2.03 上会导致读取失败。
   - 日期目录名 `YYYY-MM-DD`；单页上限约 50 条；结果升序时从尾部倒读；日期目录的 `childCount` 可能按条目计数（JPG+ARW 两条但合并为一张）。
   - 资源 URL 规则：同一 objectId 查询串（`?!<n>!...`）下换前缀/扩展名——`TN_` 缩略图、`SM_`、`LRG_`、`ORG_` 原图；`protocolInfo` 标 `JPEG_TN/JPEG_SM/JPEG_LRG`；视频为 `ORG_CLIPxxxx.MP4`（`AVC_MP4`）。
   - 无模组时 `ORG_*.ARW` 返回 404（见 §2.2 第 2 条）。
   - → 对 M5 的意义：DLNA 64321 是**只读、不占用 PTP 会话**的另一条路，但要求相机处于「发送到智能手机 / 手机浏览」模式（与 PTP 遥控互斥，且需用户手动进入），且拿不到 RAW。可作为能力探测驱动的**备选路线**记录，V1 主线仍走 PTP。
2. **5GHz 优先连接**（Android 版本差异）：API 34+ 用 `setPreferredChannelsFrequenciesMhz`；API 31–33 用 `setBand(WIFI_BAND_5_GHZ)` 严格请求约 15 s 后回退；需 `CHANGE_NETWORK_STATE` 权限、`is5GHzBandSupported()` 判定；通过 `Network.openConnection(url)` 走相机网络。→ M2 可吸收 API 用法；**本机 2.03 原厂 P2P 热点已实测为 5GHz / 5825MHz**（见 `A7C_CAPABILITY.md` §4），但 5GHz 下实际吞吐上限尚未实测。
3. **NFC 与 WSC**：A7C 标签是 `application/x-sony-pmm`（`android.com:pkg = com.sony.playmemories.mobile`），含 Wi-Fi WSC TLV（SSID `0x1045`、网络密钥 `0x1027`、MAC `0x1020`）；系统可能被官方 App 抢默认，需引导用户清除默认。→ M2 可作为可选入网方式参考（本项目 V1 未承诺 NFC）。
4. **扫码格式**：除 `W01:` / `WIFI:` 外，还支持 `CAMERA:IP:...;PORT:...`、JSON、URL、裸 `ip:port`、含 IP 的 `key:value`。→ 比 §1.2 第 11 条更宽松的解析集合，M2 可一并支持。
5. **蓝牙唤醒（依赖模组）**：App 订阅 `8000CC00` 的 `CC05/CC01/CC02` 通知 → 模组触发打开相机传输界面与热点 → App 轮询 `CC06/CC07` 读取 SSID/密码（格式 `[len+2, 0, 0] + 字符串`）→ 自动加入热点。**无模组时不可用**；A7C 原厂无 `CC08` 正是原因。→ 本项目不做模组，仅作背景知识记录。
6. **App 与渲染工程**：WebView 壳 + HTML5；`bridge.httpRequest`（≤4 MB 响应）/ 流式下载 / SAF；离线滤镜包（最多 18 个 Look、单包 ≤64 KiB）；2K 16 位预览源 + WebGL2 渲染；大量 Node/Playwright UI 回归。→ 渲染与 LUT 不在本项目 V1 范围；UI 回归做法可参考。

### 3.3 不采用 / 红线

- 机身模组、内存补丁、固件偏移、第三方固件运行库——均不采用、不转录。
- 其 App 是 WebView 壳，本项目是 Flutter + 纯 Dart 协议层，技术路线不同，不共享代码。

---

## 4. ProductivityToys/sevensee（SevenSee）

### 4.1 是什么

- 面向初代 Sony A7C 的「机内扩展 + 配套 App」：机内服务（安装到相机，设置菜单新增第 7 页触控菜单）+ iOS/Android/桌面配套 App；官网 <https://sevensee.app>。
- **仓库本身只有 `README.md`、`docs/INSTALL_GUIDE.md` 与截图**，无源码、无 LICENSE 文件（闭源，仅发布 Release 安装包）。
- **作者/团队**：Productivity Toys（GitHub `ProductivityToys`）；README「Contributors & Acknowledgements」致谢 **@SummerMrX（夏天）**。
- 版本：README 标 `PUBLIC BETA 0.6.0`；安装指南文档为 v0.5.0-beta.2，写明仅支持初代 ILCE-7C **固件 2.00**（自动校验型号与固件指纹）。

### 4.2 文档中的公开自述（第三方自述，本项目未复核）

- **安装**：USB「海量存储器」连接 → 安装器切到 USB 服务模式（短暂断开重连）→ 写入机内服务并校验；提供一键卸载与紧急旁路（SD 根目录放 `SEVENSEE.OFF` / `SEVENSEE.DISABLE` 空文件）；安装前备份原厂无线配置。→ **属机身固件级改造，本项目不做**。
- **配对/连接**：机内第 7 页「配对新设备」；App 支持「蓝牙附近发现 + 6 位数字验证码确认」「扫配对二维码」「同局域网 IP 配对」；Android 安装器可自动完成配对。
- **Wi-Fi 配置**：App 通过蓝牙扫描并下发路由器密码（免相机屏输入），也支持连手机热点。
- **速度自述**：5 GHz Wi-Fi 下传视频约 ~4.8 MB/s，2.4 GHz 约 ~1 MB/s（快 3–5 倍）。注意这是「相机接入 5 GHz 路由器/手机热点（STA）」且依赖其机内服务的场景，与本机的 **原厂 P2P 热点 5GHz / 5825MHz（实测）** 是两件事；该 ~4.8 MB/s 未在本机复核。
- 机内服务声明对 SD 卡照片/视频**只读**；OTA 包 `.svsota` 校验签名；一键反馈整理本地脱敏诊断信息（不含 Wi-Fi 密码/配对密钥）。

### 4.3 对 50ni-image 的价值与边界

- **无代码/协议细节可借**：闭源、无许可证；只能作「同赛道产品」与公开自述参考，不能复制其安装包、文档或截图。
- 可参考的产品/交互思路：
  - 5 GHz 吞吐（~4–5 MB/s）被其作为传图卖点；本机 2.03 原厂 P2P 热点实测为 5GHz / 5825MHz（§4），而历史上 ≈1 MB/s 吞吐来自第三方参考机抓包 → 提示「P2P 热点频段」与「相机作 STA 接入外部 5 GHz AP」、以及「实际吞吐上限」仍是三件不同的事（对应 `A7C_CAPABILITY.md` §4/§5 第 8 条）。
  - 配对三种入口（6 位验证码 / 扫码 / IP）与设备发现交互，对 M2 连接页有参考价值；但**不能照搬**——本项目 PTP 配对是 GUID 绑定，且 A7C 2.03 实测免配对（见 `A7C_CAPABILITY.md` §1.2）。
  - 「脱敏诊断一键反馈」与本项目「导出诊断包（脱敏）」方向一致。
  - 安装器的备份/校验/回滚与安全旁路设计，若未来做安装或诊断引导可借产品化思路（本项目纯客户端、无安装环节）。
- **边界**：本项目不装模组、不写相机文件、不做蓝牙配网/机内服务；sevensee 的机内服务类能力一律不采用。

---

## 5. 综合评估：哪些值得借鉴、哪些待核实

| 方向 | 来源 | 目标阶段 | 建议 | 状态 |
|---|---|---|---|---|
| RemoteTransfer `0x923B`–`0x923E` 枚举/取图（不锁相机） | SonyCompanion（6700 实测） | M5 前置 / B2 ② | **优先核实** A7C 2.03 的 `GetDeviceInfo` 31 个操作码是否含这 4 个码；若含，用它替代/补充 `0x9212` 路径 | **待用户实机核实** |
| 0xD21D 语义与录像键不生效 | SonyCompanion 对照 A7C 真机 dump | B2 ④ / M4 | 排查方向：① A7C `0xD21D` 为 `Range 0..2`、`DispOnly`，可能只读指示；② 相机 `0x500E` 是否在 Movie 模式；③ 是否需先切模式再按 `0xD2C8` | **待用户实机核实** |
| 单会话串行调度（优先级队列、让出 PTP 槽位） | SonyCompanion 架构 | M2/M5 | 设计阶段吸收（本项目已有 `TransactionEngine` 串行队列，可加优先级与取消） | 设计参考 |
| `WifiNetworkSpecifier` + `Network.socketFactory` 绑定 | SonyCompanion、a7c-lut-studio | M2 | 必做：否则流量走蜂窝 | 设计参考 |
| SSDP 发现 / 固定网关 / `/24` 扫描 / 接口优先级 | SonyCompanion | M2 | 与 64321 `DigitalImagingDesc.xml` 能力探测互补 | 设计参考 |
| 扫码 `W01:`/`WIFI:`/宽松格式、NFC WSC | 两者 | M2 | 可选增强；注意 A7C 无 BLE 唤起 | 设计参考 |
| LiveView `0xFFFFC002` 宽松解析（offset 0 / 偏移量头 / SOI-EOI 扫描）、`0xD221` 写 1 | SonyCompanion | M3 | 三档解析已实现；真机已确认该路径可连续出帧并显示，帧头具体长度未记录 | 已实现/真机部分确认 |
| `0x9209` 二级枚举列表（mode 3） | SonyCompanion | 多机型兼容 | 后续解析器容错项，A7C 当前未触发 | 低优先级 |
| 属性写入延迟重读、模式判定 `0x500E` | SonyCompanion | M4 | 写后重读校验；模式值按 A7C 实测修正 | 设计参考 |
| DLNA 64321 只读浏览/下载（JPG/视频；RAW 需模组） | a7c-lut-studio（A7C 2.03 实测） | M5 备选 | 仅作备选；与 PTP 遥控互斥、需相机手动进入，RAW 不可得 | 记录，不排期 |
| 缩略图 LRU、可视区优先、流式写相册、EXIF 头解析 | SonyCompanion | M5 | 工程做法参考 | 设计参考 |
| 7790 式本地 HTTP 限流/超时 | a7c_custom_lut | 未来（非 V1） | 若做局域网/诊断服务再参考 | 记录 |
| 机身模组 / BLE 写钩子 / DLNA RAW 补丁 / 固件偏移 | a7c_custom_lut、a7c-lut-studio | — | **不做**（超出纯客户端路线，触及 clean-room 红线） | 明确排除 |
| 「机内服务 + 配套 App」闭源路线（仅产品参考） | sevensee | — | **不做机内服务**；配对入口/诊断反馈/安装器回滚等交互设计可参考 | 仅背景 |
| 5 GHz 传输速度自述（~4.8 MB/s vs 2.4 GHz ~1 MB/s） | sevensee 文档（第三方自述，未复核） | 吞吐参考 | 本机原厂 P2P 热点已实测 5GHz / 5825MHz；其 ~4.8 MB/s 属相机作 STA 接入外部 5 GHz AP 且依赖机内服务，不直接适用 | 第三方自述，待实测 |

### 待核实清单（都需要用户在 A7C 上实测，AI 不代跑）

1. A7C 2.03 `GetDeviceInfo`（303 B）的 31 个操作码完整列表，是否包含 `0x923B`/`0x923C`/`0x923D`/`0x923E`。→ 决定 B2 ② 是否可改走 RemoteTransfer（不锁相机）。
2. 录像键：相机 `0x500E` 当前值/模式档位；在明确切到视频档后重试 `0xD2C8`；观察 `0xD21D` 是否出现 1/2；对照 `0xD21F`（A7C 为 FELock 指示）。
3. ~~A7C `GetObject 0xFFFFC002` 是否可用于取景~~ → **真机已确认**：2026-12-29 取景页经该路径连续取到帧并显示（三档宽松解析兜底）；帧头具体长度（8/16 字节）未记录，后续抓包可补。
4. ~~A7C 是否支持 5GHz 相机热点~~ → **已实测闭环**：原厂 P2P 热点 `DIRECT-auE1:ILCE-7C` 为 5GHz / 5825MHz（见 `A7C_CAPABILITY.md` §4）；**剩余待实测**：5GHz 热点下的实际吞吐上限，以及 sevensee 所述「相机作 STA 接外部 5GHz AP」场景。
5. A7C 上 DLNA 64321 的 `XPlsDesc.xml` 能力与 `ORG_` 行为（若走备选路线）。

---

## 6. 作者与致敬名单（汇总，摘自上列各项目 README / NOTICE）

> 以下名单来自各参考项目自己的 README 致谢段落与 `NOTICE.md`；本项目（50ni-image）仅作转记与感谢，与这些作者/项目**无隶属、合作或背书关系**，不代表其认可本项目。

| 来源项目 | 作者 | 该项目 README / NOTICE 中致敬或提及的作者 |
|---|---|---|
| SonyCompanion | Zephyr（`Zephyr73`） | Vereș Deni-Alex（veresdenialex.com）；第三方库作者见其 `THIRD_PARTY_NOTICES.md` |
| a7c_custom_lut | edwardvon | dino2048（`ZV-E10-Custom-LUT`）、751K（`sony-look-bridge`）、ma1co（`Sony-PMCA-RE`） |
| a7c-lut-studio（索创） | Evan（`chanhf`） | edwardvon（`a7c_custom_lut`、`a7c_lut_studio`）、kalicyh（`ImagingEdge-Next`，MIT）、Zephyr73（`SonyCompanion`）、nolan2628（`ZVE10-Plugin`）、HYPOXIC（Sony Camera BLE Control Protocol）、王总、郑星星儿、cmsang、a7c 交流群开发者们；`NOTICE.md` 另致谢 `chanhf/sony-a7c-playback-focus-2.03`、`chanhf/sony-a7c-dualhud-2.03`、`yyffqq261020-yu/sony-a7c-fw203-adapter`、`zxc8023xiao-cell/a7c-look-focus-dualexp` |
| sevensee（SevenSee） | Productivity Toys（GitHub `ProductivityToys`） | @SummerMrX（夏天）（README「Contributors & Acknowledgements」）；仓库无源码、无 LICENSE 文件 |

## 7. 使用规则（许可与 clean-room）

- SonyCompanion、a7c_custom_lut、a7c-lut-studio 均为 **GPL-3.0**；本项目为 **Apache-2.0**。**不复制任何源码、资源或注释文本**；只记录公开的协议事实（操作码、字段布局、时序）与工程思路，并由本项目独立实现。
- sevensee 仓库**无源码、无许可证**：只可引用其公开文档中的产品自述并标「第三方自述，未复核」；不复制其文档、截图或安装包。
- 引用协议事实时在 `G:\git\sony-camera-protocol` 的对应功能域文档标注来源与核实状态（「公开开源项目实测，某机型」≠「A7C 已实测」）；未在 A7C 验证的一律写「待实测」。原 `docs/spec/` 已迁出，见 `AGENTS.md` §7.3。
- 固件级改造内容（模组、内存补丁、固件符号与偏移、第三方固件运行库）不进入本仓库任何文档与代码。
- 上游文字/数据如需引用，只做事实转述，不整段摘抄。
