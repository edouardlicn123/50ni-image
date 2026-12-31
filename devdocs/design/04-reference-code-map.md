# 04 · 浅克隆参考项目代码地图（只读检查）

> 状态：代码地图 v1（2026-12-29）；检查对象为本地浅克隆（`git clone --depth 1`），**只读、不入本仓库**。
> **迁移说明（2026-12-31）**：本表「对应文档」列中的 `docs/spec/` 为历史路径；协议规格已重写整理迁出至 `G:\git\sony-camera-protocol`，来源与文件级索引以该项目 `CODE_MAP.md` 为准（见 `AGENTS.md` §7.3）。本笔记保留作为源码核对留痕。
>
> 目的：把四个外部参考项目的目录结构、关键文件、协议常量与工程模式定位成一张可复查的地图，供 `docs/REFERENCE_PROJECTS.md`（对外评估）与 `03-external-reference-notes.md`（事实来源/核实状态）回溯。
> **clean-room 红线**：SC / ACL / ALS 均为 GPL-3.0，SSE 无源码无许可证；本文只记「文件在哪、做什么、公开协议事实是什么、行号是多少」，**不拷贝源码、注释、命名或固件内部信息**（固件地址/偏移/符号/内存补丁一律不转录）。引用协议事实须标「第三方实测机型」，未在本机 ILCE-7C 2.03 验证的一律「待实测」。

## 0. 本地副本与规模

| 代号 | 仓库 | 本地路径 | 文件数 | 技术栈 | 与 50ni-image 的对应层 |
|---|---|---|---|---|---|
| SC | `Zephyr73/SonyCompanion` | `/media/edo/data/git/SonyCompanion/` | 210 | Kotlin + Compose，Gradle 多模块 | 协议层 + 平台胶水 + UI 架构（**最高相关**） |
| ACL | `edwardvon/a7c_custom_lut` | `/media/edo/data/git/a7c_custom_lut/` | 266 | 相机侧 C/ASM 模组 + PC Python 工具 | 仅 A7C 2.02 BLE/Wi‑Fi/DLNA/7790 的第三方实测背景 |
| ALS | `chanhf/a7c-lut-studio` | `/media/edo/data/git/a7c-lut-studio/` | 144 | 相机侧 C 模组 + Android Java WebView 壳 + HTML5/JS | Android 网络绑定 + DLNA 64321 + 扫码/NFC 的客户端实现参考 |
| SSE | `ProductivityToys/sevensee` | `/media/edo/data/git/sevensee/` | 13 | 仅 README + 安装指南 + 截图（闭源） | 同赛道产品/交互自述参考 |

---

## 1. SonyCompanion（SC）代码地图

### 1.1 模块与依赖

`settings.gradle.kts:24-29` 定义 5 个模块，依赖方向见 `docs/ARCHITECTURE.md:9-33`：

```
:app ──▶ :core:ble ──┐
     ──▶ :core:ptp ──┼──▶ :core:model
     ──▶ :core:db  ──┘
build-logic/convention（6 个 Gradle 约定插件）
```

- `:app` 93 文件（56 main `.kt` + 12 test `.kt`）；`:core:ptp` 41 文件（25 main + 15 test）；`:core:ble` 11 文件（8 main + 2 test）；`:core:model` 7 文件；`:core:database` 10 文件（Room v5）。
- `:core:ptp` 依赖 `com.jcraft.jsch` 与 `androidx.exifinterface`（`core/ptp/build.gradle.kts:10-14`）；`targetSdk = 36`（`docs/PROTOCOLS_AND_HARDWARE.md:26`）。

### 1.2 `core/ptp` 25 个主源文件

根前缀：`/media/edo/data/git/SonyCompanion/core/ptp/src/main/kotlin/com/sonycompanion/core/ptp/`

| 文件 | 一行职责 | 关键行 |
|---|---|---|
| `PtpConstants.kt` | ISO 15740 + Sony 操作/响应/事件/属性/控制码常量表 | 见 §1.3 |
| `PtpIpDiscovery.kt` | 直连 AP → SSDP M‑SEARCH → `/24` 并行扫描与 SSH banner 判别 | `:28-94,125-231` |
| `PtpIpSession.kt` | PTP/IP 双 socket、握手分帧、可选 SSH 端口转发、事件/探测处理 | `:71-101,396-556,575-728` |
| `PtpObjectParser.kt` | `DeviceInfo`/`ObjectInfo`/u32 数组解析、`supportsRemoteTransfer`、文件夹递归 | `:23-27,39-69,173-182` |
| `SonySdioProtocol.kt` | SDIO 握手、Legacy 媒体模式、传输抽象、`PreSizedByteArrayOutputStream` | `:11-72,109-157` |
| `SonyRemoteTransferParser.kt` | `0x923B` 日期列表 / `0x923C` 内容信息列表二进制解析 | `:23-188` |
| `SonyRemotePropCodec.kt` | `0x9209` 曝光/AF/WB/模式数值格式化、选项提取、Touch AF 坐标打包 | `:42-246` |
| `SonyExtPropParser.kt` | `0x9209` 描述符流解析 + `0x9205` 值编码（含 mode 3 次级枚举 quirk） | `:34-151,188-206` |
| `SonyPropDumpFormatter.kt` | 全量/creative look 诊断文本格式化 | `:10-121` |
| `SonyLiveViewParser.kt` | `0xFFFFC002` 零拷贝 JPEG 切片提取（三档兜底） | `:41-140` |
| `SonyRemoteSession.kt` | 单线程 `SonyRemoteActor`：帧轮询、属性同步、S1/S2/录像/Touch AF | `:90-94,141-148,255-301,477-489,608-618` |
| `SonyCameraColorGuard.kt` | PP↔Creative Look 互斥、blocker 评估、一键解锁 | `:5-18,97-99,119-126,163-242,461-473` |
| `SonyCreativeLookApplier.kt` | Creative Look 映射解析、写入序列、快照/Undo/复位 | `:192-243,294-316,356-423` |
| `SonyPictureProfileApplier.kt` | Picture Profile (`0xD23F` + 25 子参数) 评估/写入/读取 | `:36-40,597-629` |
| `SonyWhiteBalanceApplier.kt` | 共享 WB 顺序、色温/偏移编解码、G‑M 符号反转 | `:52-54,111-118,130-188` |
| `MediaSessionActor.kt` | 单线程 `SonyMediaActor`、3 级优先级调度、会话重附着 | `:78-80,87-144,178-267,325-419` |
| `MediaCatalogScanner.kt` | RemoteTransfer 8 日期窗口分页 + Legacy 目录扫描 | `:104-111,134-187,274-303` |
| `MediaViewerFetcher.kt` | 大图预览/EXIF 头获取（`0x923E` type2 / `0x923D` / `0x1009` / `0x101B`） | `:13-15,45-56,108-115,196-219` |
| `MediaDownloadRunner.kt` | `0x923D` 4 MiB 分片流式下载与 `0x1009` 批量导入 | `:10,12-90` |
| `MediaThumbnailCache.kt` | 内存 LRU（8 MiB）+ 磁盘 LRU（64 MiB）两级缓存 | `:37-40,78-146` |
| `MediaStoreSaver.kt` | `IS_PENDING` 零临时文件直写 MediaStore、已导入文件名查询 | `:25,57-68,76-126,133-196` |
| `MediaMetadataExtractor.kt` | `ExifInterface` + 手写 TIFF/IFD0/ExifIFD 回退（ARW 512 KB 截断） | — |
| `MediaComparators.kt` | `DESC_CAPTURE` / `ASC_CAPTURE` 按拍摄日期排序 | — |
| `UsbPtpSession.kt` | Android USB Host bulk PTP/MTP 客户端、`CameraMediaItem` 定义 | — |
| `UsbPtpProbe.kt` | USB VID `0x054C` 只读枚举与 `0x1001` 探测 | — |

### 1.3 可核对的协议常量与事实（SC 源码，6700 实测）

- **传输与发现**（`PtpConstants.kt:7-16`、`PtpIpDiscovery.kt:28-94,194-231`）：`PTPIP_DEFAULT_PORT=15740`、`SSH_ACCESS_AUTHEN_PORT=22`、`DEFAULT_CAMERA_DIRECT_IP="192.168.122.1"`、`SONY_USB_VENDOR_ID=0x054C`；SSDP ST = `urn:schemas-sony-com:service:ScalarWebAPI:1` 与 `upnp:rootdevice`，发往 `239.255.255.250:1900`；`/24` 并行扫描 `Semaphore(48)`、单主机 260 ms、接口优先级 `ap*/swlan*=0, wlan*=1, 其他=2`，跳过 `tun/tap/wg/tailscale/rmnet/ccmni`；判定「像 Sony」：15740 通，或 22 通且 SSH banner 96 B 不含 `OpenSSH`/`dropbear`。
- **包类型**（`PtpIpSession.kt:717-728`）：`1/2/3/4/6/7/8/9/10/12/13/14` 对应 InitCommand(Ack)/InitEvent(Ack)/CmdRequest/Response/Event/StartData/Data/EndData/ProbeRequest/ProbeResponse（缺 5、11）；`readPacket` 限 `8..64 MiB`（`:699-713`）。
- **RemoteTransfer 精确布局**（`SonyRemoteTransferParser.kt:23-193`、`MediaDownloadRunner.kt:10,53-90`、`MediaCatalogScanner.kt:274-303`）：
  - `0x923B [slot]` → `i32 count + count × i64 UTC ms`，slot 1/2。
  - `0x923C [afterLo, afterHi, 100, slot, 0]` → 偏移 `0x90` 处 `contentCount`（上限 100000）；每 content 68 B 头（`type`: 1=still/4=movie、`contentId`、dir/fileNumber、组信息、`createdUtcMs/modifiedUtcMs/createdLocalMs/modifiedLocalMs` i64、rating/protected）+ `shotMarkCount` 跳过 + `fileCount`；每 file：`fileId=i32 & 0xFFFF`、`pathLen`+UTF‑8 路径、format(i32)、size(i64)、32 B UMID、可选 `hasImageParams`(w,h)、`hasVideoParams`(跳过 `0x4C` B)、`hasAudioParams`(跳过 `0x10` B)；跳过 `0xBA82` XML 边车；合成 handle `((slot&3)<<29) ^ ((fileId&0x1F)<<24) ^ (contentId&0xFFFFFF)`。
  - `0x923D [contentId, fileParam, offLo, offHi, sizeParam]`，`fileParam=(slot<<24)|(fileId&0xFFFF)`，4 MiB 分片，末片 `sizeParam = want | (1<<31)`。
  - `0x923E [contentId, fileParam, type]`，`type=1` 缩略图、`2` 约 1616×1080 screennail。
  - 能力判定 `PtpObjectParser.kt:23-27`：`operationsSupported` 同时含 `0x923B..0x923E`；`SonySdioProtocol.kt:11-48` 握手 `0x9201(1) → 0x9201(2) → 0x9202(0x012C，失败回退 0x00C8) → 0x9201(3)`，不发 `0x9212`。
- **LiveView**（`SonyLiveViewParser.kt:56-140`）：三档兜底——offset 0 直接 `FF D8 FF` / 8 字节头（LE `u32 jpegOffset + u32 jpegSize`）/ SOI‑EOI 扫描；返回 `JpegSlice` 零拷贝；`SonyRemoteSession.kt:608-618` 空闲属性同步 3500 ms、`MAX_CONSECUTIVE_ERRORS=15`、`MAX_TRANSPORT_ERRORS=2`、帧间 `withTimeoutOrNull(5L)`。
- **`0x9209` 属性**（`SonyExtPropParser.kt:34-151`）：DTC `0x0001..0x0008`、`0x4001..0x400A`、`0xFFFF STR`；数组标志 `0x4000`；8 字节头；**mode 3 quirk**：`formFlag==2` 后若 peek `u16 < 0x0200` 则读次级 enum 并优先采用；`isWritable = getSet!=0 && isEnabled in {1,3}`。
- **曝光/模式数值**（`SonyRemotePropCodec.kt:42-246`、`docs/PROTOCOLS_AND_HARDWARE.md:144-159,194-210`）：光圈 `0x5007/0xD20C` 低 16 位 /100；快门 `0xD20D=(num<<16)|den`；ISO `0xD21E` 低 24 位；EV `0xD20E` int16/1000；对焦模式 `0xD21B`（1=MF/2=AF‑S/3=AF‑A/4=AF‑C/6=DMF）；白平衡 `0x5005`；`0x500E` 曝光模式实机值 `0x00020003`(Still A/M)、`0x00048000`(Auto)、`0x00078051`(Movie P/A/S/M)、`0x00098059`(S&Q)；`0xD21F` 录制 `1=idle/2=rec`（6700）vs `0=idle/1=rec`（旧机身，靠 `0L in desc.enumValues` 兼容）。
- **控制码与时序**（`PtpConstants.kt:148-168`、`SonyRemoteSession.kt:287-301`、`SonyCreativeLookApplier.kt:192-243`、`SonyPictureProfileApplier.kt:36-40`、`SonyWhiteBalanceApplier.kt:52-54`）：`0x9207` 控制 `0xD2C1` S1、`0xD2C2` S2、`0xD2C8` MovieRec、`0xD2DC` Touch AF、`0xD2E4` RemoteTouch、`0xD308` WifiDirectModeOff、`0xD2E8` WifiPowerOff；`CTRL_BUTTON_DOWN=2 / UP=1`；S1 半按 160 ms，S2 按住 80 ms，写属性后 80–120 ms 重取 `0x9209`，连续参数写间隔 20–25 ms；`0xD210` G‑M 符号反转（相机负=Magenta/正=Green）。
- **Android 网络绑定**（`app/.../CameraConnectionController.kt:553-619,465-551`）：`WifiNetworkSpecifier.Builder().setSsid().setWpa2Passphrase()`，`NetworkRequest` 去 `NET_CAPABILITY_INTERNET`，20 s 超时等 `onAvailable`，`onLost` 触发停连；`WifiPtpConfig.socketFactory = network.socketFactory` 必须传给所有 Socket 与 JSch，否则流量走蜂窝。

### 1.4 `core/ble` 与 `app` 关键文件

根前缀：`/media/edo/data/git/SonyCompanion/core/ble/src/main/kotlin/com/sonycompanion/core/ble/`；8 个主文件：`SonyBleConstants.kt`（UUID 表）、`SonyBleScanner.kt`（0x012D 广播 TLV 解析 `:119-168`）、`SonyBleConnector.kt`（GATT 生命周期/有界重连 `:213-236`）、`BleGattQueue.kt`、`SonyBleLocationChannel.kt`（8000DD00 GPS `:27-59`）、`SonyGpsPayloadEncoder.kt`（89/95 B GPS 负载 `:15-67`）、`SonyBleWifiWakeController.kt`（8000CC00 唤醒 `:63-236`）、`BleCredentialParser.kt`（3 字节前缀凭据 `:8-46`）。
- BLE UUID（`SonyBleConstants.kt:9-38`）：公司 ID `0x012D`；`8000CC00-CC00-FFFF-FFFF-FFFFFFFFFFFF` 特征 `CC03/CC06/CC07/CC08/CC09/CC0A/CC0B/CC0C`；`8000DD00` GPS；`8000FF00` Remote；`8000EE00` Pairing。
- `SonyBleWifiWakeController.kt:100-115,144-236`：`CC08=[0x01]` 唤醒、`[0x00]` 关闭，`CC09==2` 跳过；`ATT 0x9D` 表示未一次性授权；900 ms 轮询 AP 就绪、总超时 16 s；凭据最多 3 次 × 800 ms。

`app` 关键文件（根前缀 `app/src/main/kotlin/com/sonycompanion/app/`）：
- `MainViewModel.kt:34-128`（持有 `AppContainer` 与 6 个 controller / 11 个 StateFlow）、`viewmodel/CameraSessionHost.kt:56-80`（单会话 PTP 锁 `prepareExclusivePtpSession()`）、`viewmodel/CameraConnectionController.kt`（BLE/QR/Wi‑Fi/USB 连接与网络释放）、`viewmodel/LiveViewController.kt`、`viewmodel/TransferController.kt`、`viewmodel/LooksController.kt`、`viewmodel/DiagnosticsController.kt`、`viewmodel/UpdateController.kt`、`viewmodel/TransferCatalogPipeline.kt`。
- `SonyQrParser.kt:14-74`：`W01:S:<ssid>;P:<pw>;C:<model>;M:<mac>;`（补 `DIRECT-` 与 `:<model>`）与 `WIFI:S:...;T:WPA;P:...;;`（`\;`/`\:` 转义）。
- `AppPermissions.kt:16-72`、`diagnostics/DiagnosticsRecorder.kt:77-103`（500 条环形缓冲 + PII 脱敏）、`LocationSyncService.kt:33-37`、`di/AppContainer.kt:19-36`、`SecretPrefsCipher.kt`（AES‑256‑GCM + AndroidKeyStore）、`di/SafTextIo.kt`（SAF 须 `"wt"` 截断写）。
- `AndroidManifest.xml:10-41`：注意其未声明 `ACCESS_NETWORK_STATE` 却使用 `ConnectivityManager`（本项目已补齐）。

---

## 2. a7c_custom_lut（ACL）代码地图

### 2.1 目录职责

顶层：`src/ui_core/`（自绘菜单底座 + `.7CM` 动态模块加载）、`src/host_svc/`（通用 Host 服务注册表）、`src/fl4_kmod/`（成像管线 LUT 内核侧）、`src/lut_view_v2/`（原生 VIEW 转发壳）、`src/zvc_boot/`（引导注入/回滚守卫/打包）、`src/sd_import/`（SD Fsys 数据层）、`src/page7_menu/`（第 7 页入口）、`src/mods/`（`lutsel`/`lutmgr`/`lcd_cal`/`wifi_shell`/`wifi_shell_lite`/`phonelink`）、`public_docs/`（2 份原厂 UI 运行时参考）、`tools/`（PC 侧构建/安装/诊断/离线测试）、`prebuilt/sd/7CM/`、`source/`、`looks/`、`picture/`。**相机侧固件改造全部不采用、不转录。**

### 2.2 `src/mods/phonelink/` 15 个文件

| 文件 | 一行职责 |
|---|---|
| `README.md` | 模块规格、会话状态机、公开行为、部署边界 |
| `API.md` | 对外协议：BLE GATT、CC06/07、Wi‑Fi、7790 HTTP、错误码、时序 |
| `IMPLEMENTATION.md` | BLE 调起、热点启动、DLNA RAW、7790 HTTP 的实现路径与协同时序 |
| `PATCH_PATH.md` | DLNA RAW 背景、行为差异与端到端验证（客户端换扩展名取 ARW） |
| `BT_TRIGGER_PLAN.md` | 蓝牙调起路线对比、Mi 10 实测 GATT/端口记录、版本变更 |
| `ui_phonelink.c` | 模块描述符、page7 入口、会话状态机、常驻帧泵与启停收尾 |
| `phonelink_bt.c` | BLE 写入 pending、远端写事件监听、CC06/CC07 数据源 |
| `phonelink_view.c` | 原厂「发送到智能手机」视图打开与缓存凭据读取 |
| `phonelink_dlna.c` / `.h` | DLNA RAW 会话期自动启用/撤销与轮询兜底 |
| `phonelink_web.c` | 7790 非阻塞 HTTP/JSON 服务、鉴权限速、静态白名单 |
| `phonelink_store.c` | SD `B:/7CM/LUTS` 包列表/上传/删除服务端逻辑 |
| `look_bundle.h` / `mod_mem.c` / `phonelink_internal.h` | 包解析/CRC、最小 memcpy、端口/超时/错误码常量 |

### 2.3 客户端可观测协议事实（第三方实测，A7C 2.02 + PHONELINK）

- **BLE `8000CC00`**（`API.md:40-55`、`BT_TRIGGER_PLAN.md:11-15`）：特征仅 `CC01`(Notify)、`CC02`(Write with response)、`CC05`(Notify)、`CC06`(Read SSID)、`CC07`(Read 密码)、FTP 组 `CC21..CC2C/CC40`；**无 `CC08`/`CC03`/`CC09..CC0C`**。触发写 `CC02=0x00`，回调 `status=0` 或 `144 (0x90)` 均按成功、`133` 重连重试；不依赖 CCCD、无 BLE 停止命令；pending 语义重复写忽略（`API.md:49,64,74-76,92-101`）。凭据 `[len+2, 0x00, 0x00, <ASCII>]`，未就绪 `02 00 00`，SSID ≤32 B / 密码 ≤64 B；约 3–4 s 后填充，App 保持 BLE 每 ~500 ms 轮询、最长 10–15 s（`API.md:65,72-90`）。
- **Wi‑Fi / 端口**（`API.md:16,109-114`、`BT_TRIGGER_PLAN.md:138-186`）：热点 `DIRECT-*`，网关 `192.168.122.1`，手机 `192.168.0.x/16`；会话中 `wlan0` STA 断开，退出后热点关闭、数十秒重连原 Wi‑Fi；监听 `64321`（`/dd.xml` 200，`/` 为含 `SonyImagingDevice` 的 404）、`60151`、`7790`、`7777`。
- **DLNA RAW**（`PATCH_PATH.md:19,66,143-147`、`README.md:29,85`）：把 `/ORG_<name>.JPG?...` 换 `.ARW` 沿查询串 → 200 + 原生 ARW（`II*\0`），`Content-Type` 仍是 `image/jpeg`。**无模组时 404**。
- **7790 HTTP**（`API.md:125-209,333-410`、`phonelink_web.c:27-51,1142-1149,1520-1610`）：HTTP/1.1 单连接、`Connection: close`、空闲 15 s、头 ≤4 KiB/体 ≤64 KiB、CORS `*`；`/api/v1/*` 需 `X-Cam-Token`（6 位，字符表 `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`，来自 `B:/7CM/WEB/CONFIG.TXT`），失败 5 次冷却 10 s；路由 `GET /api/v1/info|packs|packs/<name>`、`PUT/DELETE /api/v1/packs/<name>`；错误码 `400/401/404/409/413/422/500/501/503`。
- **状态机与回滚**（`README.md:50-70,95`、`phonelink_internal.h:24-34,70`）：`IDLE→STARTING→SERVING→STOPPING→IDLE`；启动超时 25 s、就绪宽限 4 s、拒绝快速回滚 2 s、空闲 10 分钟（仅 7790 请求续期）；端口占用切屏前回滚。
- **`src/host_svc/`**（`通用服务能力与调用方式.md:312-365`）：13 项非阻塞能力；NET v1 仅 socket 原语、`local_ip` 热点模式可能为空 → 客户端固定 `192.168.122.1`；PM v1 休眠保护；IPC/PROC/SD 能力。
- **`tools/`**：主机侧离线测试 `test_phonelink.py` + `phonelink_host_test.c`（7790 契约、就绪/超时/回滚/BLE pending）、`test_ui_mod_loader.py`、`test_ui_modules.py`、`test_wifi_ui.py`、`test_wsh_lite.py`、`test_look_v2.py`、`test_pack_offline.py`、`test_upstream_import.py`、`test_install.py`、`test_prebuilt.py`；PC 安装/诊断 `build_all.py`、`camera_install.py`、`diagnose.py`（只读）；色彩验收 `tools/look/`、`tools/accept/`。

---

## 3. a7c-lut-studio（ALS）代码地图

### 3.1 Android App 与 JS 核心

`android-app/` 结构：`app/src/main/java/com/chanhf/a7clut/{MainActivity,QrScanActivity,SonyBleWake}.java`；`app/src/main/assets/www/js/{app,config}.js` + `components/`（12 个 `<lut-*>` 组件）+ `core/`（15 文件）；`test/`（Node 纯函数 + Playwright UI 回归 + mock 相机）；`tools/`（PowerShell 构建）；`library-template/`（18 个 `.bin` 滤镜包）。

`js/core/` 15 文件与职责：

| 文件 | 角色 | 关键行 |
|---|---|---|
| `bridge.js` | JS↔`AndroidLut` 异步桥（HTTP、扫码、Wi‑Fi、BLE、NFC、SAF、流式下载） | `:81-97,133-165,203-262,474-510` |
| `camera_api.js` | 7790 LUT HTTP JSON 客户端、`X-Cam-Token`、上传 | `:7-64` |
| `camera_link.js` | 扫码/NFC/BLE 后的连接编排（连热点、等待、重试 DLNA） | `:30-147` |
| `camera_payload.js` | 二维码/文本/JSON/NDEF/WSC/Sony PMM 载荷纯函数解析 | `:8-161,199-289,317-324` |
| `dlna.js` | 64321 SOAP 发现、会话、ContentDirectory 浏览、DIDL、ORG URL、队列 | `:1-2,9-28,243-300,305-364,379-515,528-598,643-708,789-796,966-1020,1333-1396,1589-1627` |
| `crc32.js` | 标准 CRC‑32/IEEE，`0xEDB88320` | `:1-19` |
| `bytes.js` / `store.js` / `logger.js` | 字节/编码/容量；`a7clut.camera` 等 localStorage 状态；环形日志 | `store.js:45-64,80-92` |
| `library.js` / `packs.js` / `zvlook.js` / `monitor.js` | 在线库、ZVLOOK 包仓库与解析、监看资源 | — |
| `renderer.js` / `renderer_gl.js` | CPU / WebGL2 Look 渲染 | — |

### 3.2 可核对协议事实（客户端源码，A7C 2.03 实测）

- **DLNA 64321**（`dlna.js`）：默认 `192.168.122.1:64321`，UA **`ImagingEdge4Linux`**（`:9,16-28`）；超时 15 s；发现顺序 `GET /DmsDescPush.xml → /dd.xml → /DmsDesc.xml`（`:406-428`）；SOAP action `urn:schemas-sony-com:service:XPushList:1#X_TransferStart` / `X_GetPushRoot` / `X_TransferEnd`（body `<ErrCode>0</ErrCode>`）与 `urn:schemas-upnp-org:service:ContentDirectory:1#Browse`（`:430-515`）；**无自定义 `X_*` HTTP 头**（`X_*` 是 action 名），A7C 2.03 **无 `X_GetContentList`**（`:1-2,462,1333-1342`）；`Browse` 字段 `ObjectID/BrowseFlag=BrowseDirectChildren/Filter=*/StartingIndex/RequestedCount/SortCriteria`，**`SortCriteria` 必须空串**（`:483-495,587-598`）；单页请求 200、实际约 50、上限 1200、日期并发 3、缩略图并发 8（`config.js:51-62`）；升序时从 `TotalMatches - 页大小` 向 0 倒读（`:528-547,658-687,750-779`）；ORG 合成 `/ORG_<stem>.<ext>?!<oid>!http-get:*:image/jpeg:DLNA.ORG_PN=NONE!!!!!`（`-`/`*`/`:` → `%2d`/`%2a`/`%3a`，`:305-364`）；`rawDerived=true` 不等于相机真有 RAW，404 为预期（`:1110-1123`）；区分 `JPEG_TN/TN_`、`JPEG_SM/SM_`、`LRG_/MED_`、`ORG_`（`:330-346`）。
- **扫码/连接载荷**（`camera_payload.js:60-161,242-250`）：`WIFI:`（大小写敏感，`S` 必需）、`W01:`（`S`/`P` 必需，有 `C` 时 SSID=`DIRECT-${S}:${C}`）、`CAMERA:IP:...;PORT:...;NAME:...`（PORT 默认 64321）、JSON、URL、裸 IPv4[:port]、通用键值（含 `IP/HOST/ADDRESS`）；`\;`/`\\` 转义；文本夹带正则 `:242-250`；Wi‑Fi 密码**不写 localStorage**（`camera_link.js:30-32,58`）。
- **NFC / WSC / Sony PMM**（`AndroidManifest.xml:52-84`、`MainActivity.java:191-329`、`camera_payload.js:199-289,317-324`）：MIME `application/vnd.wfa.wsc`、`application/vnd.sony.cam`、`application/vnd.sony.camera`、`application/com.sony.cam`、`application/x-sony-pmm`；WSC TLV 大端 `0x1045` SSID / `0x1027` Key / `0x1020` MAC；Sony PMM 样例头 `00 01 00 01`，SSID 条目 `0x1010`、密码 `0x1001`；`android.com:pkg = com.sony.playmemories.mobile` 可能被官方 App 抢默认。
- **BLE wake**（`SonyBleWake.java:35-44,53-59,61-71,168-172,278-285,543-619,640-717,831-841`）：Sony ID `0x012D`，扫描 20 s 低延迟；名称前缀 `ILCE-/ILME-/ZV-/DSC-/NEX-/SLT-`；广播 `0x21/0x22` bit `0x40` 判配对模式；MTU 185、最多 3 次连接；订阅 `CC05 → CC01 → CC02` CCCD（notify `01 00`、indicate `02 00`）；无 `CC08` 时依赖机内模组 PHONELINK 路径；轮询 `CC06/CC07` 非空，wake 超时 34 s；凭据跳过最多 3 字节头。
- **Wi‑Fi / 5GHz**（`MainActivity.java:368-509,511-529,615-669`）：API ≥34 `is5GHzBandSupported()` + `setPreferredChannelsFrequenciesMhz`（5180–5885 MHz 列表 `:368-373`）；API 31–33 `setBand(WIFI_BAND_5_GHZ)` 严格 15 s 后不限频段重试；API ≤30 不设频段；`NetworkRequest` 去 `NET_CAPABILITY_INTERNET`；私网判定 `192.168.*/10.*/172.*/loopback/.local` 后 `cameraNetwork.openConnection(url)`；回退 `WifiNetworkSuggestion` / `WifiConfiguration`。
- **HTTP 桥 / 下载 / SAF**（`MainActivity.java:99-112,1228-1438`、`bridge.js:203-262,474-510`）：`httpRequest` 15 s 连接/30 s 读取、响应上限 **4 MiB** Base64；`downloadUrl` 64 KiB 缓冲、≥400 ms 报进度、API ≥29 `MediaStore.Downloads` 写 `Download/A7CLUT` + `IS_PENDING`；SAF `ACTION_OPEN_DOCUMENT`、bin ≤8 MiB。
- **测试**（`android-app/test/`）：`camera_link_unit.mjs`（扫码/WSC/NDEF/PMM）、`dlna_unit.mjs`（URL/分类/日期/RAW 筛选）、`mock_camera_init.js`（64321 + 7790 + 扫码/Wi‑Fi/BLE/NFC 全 mock）、`ui_v020..v039_check.cjs`（Playwright UI 回归，含 v032 空 SortCriteria/单页 50/倒读）；多数脚本硬编码作者 Windows 路径，非开箱可移植。
- **7790 客户端行为**（`camera_api.js:7-64`、`components/lut-camera.js:349-490`、`camera-module/SD卡/ZVC/APP.JS:67-148,241-378`）：默认 7790、`X-Cam-Token` 可选、错误码与 ACL 一致；模组默认免口令，`CONFIG.TXT` 设 `token=ABCDEF` 启用。
- **`NOTICE.md`**（`:9-23`）：上游 `edwardvon/a7c_custom_lut`(GPL‑3.0)、`edwardvon/a7c_lut_studio`(未声明许可)、`kalicyh/ImagingEdge-Next`(MIT，DLNA 流程与扫码)、`Zephyr73/SonyCompanion`(GPL‑3.0)、`nolan2628/ZVE10-Plugin`(GPL‑3.0)、HYPOXIC BLE 文章、ZXing 3.5.3(Apache‑2.0)。

---

## 4. sevensee（SSE）代码地图

仓库仅 13 个文件：`README.md`、`docs/INSTALL_GUIDE.md`、`assets/icon.png`、`docs/guide-images/01..10-*.png`。**无源码、无 LICENSE**；以下均为第三方自报，未独立复核（行号见 `docs/REFERENCE_PROJECTS.md` §4 / `03-external-reference-notes.md` #21–25）：

| 主题 | 自报内容 | 来源行 |
|---|---|---|
| 版本/机型 | 仅初代 ILCE‑7C 固件 **2.00**，安装器校验型号与固件指纹 | `INSTALL_GUIDE.md:4` |
| 安装/旁路 | USB 海量存储 → USB 服务模式；SD 根 `SEVENSEE.OFF` 跳本次启动、`SEVENSEE.DISABLE` 关自启；SD 照片/视频只读 | `:7,15-19,48-62,141-144` |
| 配对三入口 | 蓝牙附近发现 + 6 位数字验证码 / 扫配对二维码 / 同局域网 IP 配对 | `:112-115` |
| Wi‑Fi 配置 | App 经蓝牙下发路由器密码；可切手机热点 | `:116-118` |
| 速度 | 5 GHz ≈4.8 MB/s（2.4 GHz ≈1 MB/s，快 3–5 倍）——**相机作 STA 接外部 AP 且依赖机内服务** | `:118,155` |
| OTA / 反馈 | `.svsota` 签名校验；一键反馈脱敏诊断（不含密码/密钥） | `:124-127,157-158` |

---

## 5. 与 50ni-image 的映射与核对发现

### 5.1 事实 → 文档/阶段映射

| 方向 | 来源定位 | 50ni-image 落点 | 状态 |
|---|---|---|---|
| RemoteTransfer `0x923B–0x923E` 精确布局与能力判定 | SC `PtpConstants.kt:56-66`、`SonyRemoteTransferParser.kt:23-193`、`PtpObjectParser.kt:23-27`、`MediaDownloadRunner.kt:10,53-90` | `docs/spec/04`、`docs/spec/07` §3.1；M5 主路径候选 | **A7C 待核实**（需 dump `GetDeviceInfo` 31 操作码） |
| LiveView 三档解析 + 3500 ms 空闲同步 | SC `SonyLiveViewParser.kt:56-140`、`SonyRemoteSession.kt:608-618` | `docs/spec/07` §1.2；M3 | 真机已可连续出帧并显示（M3 三档兜底）；帧头长度待抓包记录 |
| `0x9209` mode 3 次级枚举 | SC `SonyExtPropParser.kt:46-130` | `docs/spec/05`；多机型容错 | A7C 未触发（FormFlag 仅 0/1/2） |
| 单会话 actor 三级优先级 + 让出槽位 | SC `MediaSessionActor.kt:78-267`、`docs/ARCHITECTURE.md:56-78` | M2/M5 并发模型（本项目已有 `TransactionEngine` 串行队列） | 设计参考 |
| `WifiNetworkSpecifier` + `socketFactory` 绑定 / 5GHz API | SC `CameraConnectionController.kt:553-619`；ALS `MainActivity.java:368-509` | M2（`camera_platform` 已实现进程级 `bindProcessToNetwork`） | 设计参考；**5GHz 热点本机已实测** |
| 扫码 `W01/WIFI/CAMERA/JSON/URL/裸IP` + NFC WSC/PMM | SC `SonyQrParser.kt:14-74`；ALS `camera_payload.js:60-161,199-289` | M2 可选增强（当前为直连 IP + SSID 输入） | 设计参考 |
| 媒体缓存/EXIF 头/流式 MediaStore | SC `MediaThumbnailCache.kt`、`MediaMetadataExtractor.kt`、`MediaStoreSaver.kt` | M5 工程做法 | 设计参考 |
| DLNA 64321 只读备选（SortCriteria 空、ORG 合成、RAW 404） | ALS `dlna.js` 全篇；ACL `PATCH_PATH.md:19,66` | `docs/spec/07` §3.2；不排期 | A7C 2.03 第三方实测 |

### 5.2 源码核对中发现的矛盾与注意事项（以源码为准）

1. **SC 白平衡文档自相矛盾**：`docs/PROTOCOLS_AND_HARDWARE.md:123` 把 `0x5005` 的 `0x8010/0x8011` 记为 SHADE/CLOUDY，而 `SonyRemotePropCodec.kt:129-130` 记为 Cloudy/Shade，二者相反 → 以实机 enum 为准，不写死到 A7C。
2. **ALS `NOTICE.md` 与 `dlna.js` 不一致**：`NOTICE.md:11` 提到上游 MIT 项目的 `X_GetContentList`，但当前 `dlna.js:1-2,462,1333-1342` 明确 A7C 2.03 无此 action → 协议事实取 `dlna.js`。
3. **ALS `android-app/README.md:183-186` 与源码冲突**：旧文字称「蓝牙唤醒已移除」，但当前 Manifest、`SonyBleWake.java` 与 v0.3.9+ 根 README 已恢复 → 以源码为准。
4. **SSE `README.md:11`（0.6.0 beta）与 `INSTALL_GUIDE.md:1`（0.5.0‑beta.2）版本差**：安装指南可能滞后于 README。
5. **SC 无 ILCE‑7C 实机记录**：全仓搜 `ILCE-7C`/`A7C`/`7C` 无命中，所有实机结论均为 α6700 → **不可跨机型套用**（尤其 `0xD201`、`0xD21D`、`0xD21F`、`0xD23F`、PP7–9、`0xD15D`）。
6. **ALS `store.js:59-64` 持久化 7790 token，而 Wi‑Fi 密码不持久化**：本项目诊断包/凭据存储须坚持脱敏与最小化。

### 5.3 明确排除

- 三个 GPL‑3.0 项目的**任何源码、注释、命名、资源、模组二进制**；SSE 的文档/截图/安装包。
- 机身模组、固件内存补丁、固件地址/偏移/符号、第三方固件运行库、DLNA RAW 运行时补丁、BLE 写钩子。
- 6700 专有属性语义（见 §5.2 第 5 条）与 LUT 色彩渲染（超 V1 范围）。
