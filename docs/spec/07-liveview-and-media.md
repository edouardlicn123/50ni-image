# 07 · LiveView、媒体传输与辅助结构

> 状态：草案 v1（2026-12-29）
> 依据：ISO 15740 / MTP 公开规范；A7C 参考机固件 2.02 第三方抓包 `reference-2026-11`；官方 App 协议行为观察。待实测项见文内标注。
> 索引：[README.md](README.md)

## 1. LiveView 的两条路径

### 1.1 HTTP 连续流（遥控主画面）

- **URL 来源**：
  1. 设备描述（`dd.xml` / `DigitalImagingDesc.xml`）中的 LiveView 地址字段；
  2. 属性 `0xD278 LiveView URL`（推荐在会话初始化后读取）。
- **启动条件**：`LiveViewStatus (0xD221) == LiveViewSupportAndEnable` 且 URL 非空。
- **HTTP 请求**：`GET <url>`，头 `Connection: close`，须返回 `200`。
- **帧格式**：响应体为连续帧，每帧以 **16 字节头**（4 × `u32 LE`）开始：

```
+0   u32  offsetToLiveViewImage      JPEG 相对帧起始的偏移
+4   u32  liveViewImageSize          JPEG 字节数
+8   u32  offsetToFocalFrameInfo     对焦/人脸信息相对帧起始的偏移
+12  u32  focalFrameInfoSize         对焦信息字节数
+16  ...  保留/填充（直至第一个偏移指向的数据）
+..       JPEG 图像
+..       focalFrameInfo（对焦框信息）
```

- 帧总长按 `min(offsetToLiveViewImage, offsetToFocalFrameInfo) - 16 + liveViewImageSize + focalFrameInfoSize` 计算（以实际两偏移的较小者为准）。
- JPEG 直接送解码显示；`focalFrameInfo` 解析结构见 §1.3。
- 帧率受 Wi-Fi 带宽与相机输出限制；客户端只保留**最新一帧**（队列长度 1），避免积压。

### 1.2 PTP/IP 命令通道单帧（`GetObject 0xFFFFC002`）

- 请求：`GetObject (0x1009)`，参数 `[0xFFFFC002]`，DataIn 返回与 §1.1 相同的「16B 帧头 + JPEG + focalFrameInfo」结构。
- 常见轮询间隔约 33ms（≈30fps）节流；A7C 实测一次会话 1617 次轮询；带宽有限时按实际响应速度自适应。
- 需要 `LiveViewStatus == LiveViewSupportAndEnable`（`0xD221`）。
- 适用于单帧取景/能力探测；连续预览优先用 §1.1（若有 URL）。

### 1.3 focalFrameInfo 结构（摘要）

- 头部：`u16 sequence` + `u8 coordinateType` + 5 字节保留。
- 随后依次为：AF Lock 状态、焦点范围框（AF range）、AF 框、人脸框、追踪框、箭头信息。
- 每个框区：`u32 图像宽` + `u32 图像高` + `u16 框数` + 框数组；每框含 `s16 类型`、4 个 `u32` 坐标（小端）。
- 坐标类型见 `EnumCoordinateType`；具体字段偏移随相机固件不同，解析宜宽松、未知类型跳过（**待实测**确认 A7C 的完整布局）。

## 2. PostView（新拍照片预览 / 最新一张）

- 触发：`ShootingFileInfo (0xD215)`；`bit15 (0x8000)` 表示准备好，`bits0..14` 为文件 ID。
- 流程：

```
GetObjectInfo [0xFFFFC001]                   → 文件名/大小/格式
GetPartialObject [0xFFFFC001, offset, size]  → 分片拉取（A7C 客户端步长 1 MB；常见 512 KB）
SDIO_FreeObjectHandle (0x920C)               → 释放句柄
```

- 写入本地后可按需写 EXIF GPS 等信息（用户可选）。
- 下载可取消（取消后客户端丢弃当前分部并释放句柄）。
- A7C 实测：JPEG ≈0.6–0.9 MB；ARW ≈23.6 MB（压缩）/ 48–50 MB（未压缩）；Wi-Fi 实测吞吐 ≈1 MB/s。

## 3. 卡内浏览与下载

```
GetStorageIDs (0x1004)                    → u32 count + count × StorageID
GetObjectHandles (0x1007) [storage, 0, 0] → u32 count + count × handle
GetObjectInfo (0x1008) [handle]           → ObjectInfo 数据集（见 §6.2）
下载：
  SDIO_GetPartialLargeObject (0x9211) [handle, offLo, offHi, 3 MB]
  SDIO_GetPartialLargeObjectForShortVideos (0x9219) [handle, offLo, offHi, size, isLastSplit]
  GetPartialObject (0x101B) [handle, offset, size]      （或标准分片）
SDIO_FreeObjectHandle (0x920C)
```

- 内容浏览前可能需要 `SDIO_SetContentsTransferMode (0x9212)` 进入内容传输模式（见 §5）。
- 支持的属性通过 `GetObjectPropsSupported (0x9801)` + `GetObjectPropDesc (0x9802)` 预取（见 [04](04-operations.md) §3）。
- 卡内过滤：`All / Photo / Video`（客户端侧或协议侧过滤，见 `docs/A7C_CAPABILITY.md` §1.4）。
- 下载支持断点续传：`offset` 入参；客户端以分片落盘 `.part` 文件，重连后继续。
- 格式码：`0x3801 JPEG`、`0xB101 RAW (ARW)`、`0xB110 HEIF`、`0xB982 MP4`、`0xB301 3D`、`0x300B MPEG`、`0x3008 WAV`、`0x3001 Association`。
- 存储 ID：`0x10001 SLOT1`、`0x20001 SLOT2`、`0xF10001 VIRTUAL1`。

## 4. 设置文件（相机 / FTP）

- 句柄：`0xFFFFC004` 相机设置文件、`0xFFFFC005` FTP 设置文件。
- 读：`GetObjectInfo` → `GetObject [handle]`。
- 写：`GetObjectInfo` → `SendObject [handle]`（DataOut 整文件回传）。
- 结果通知：事件 `0xC209` / `0xC20A`；结果码映射：`1→-1, 2→0, 3→1, 4→2, 5→3`。
- FTP 设置文件密码：`SDIO_SetFtpSettingFilePassword (0x920F)`，参数 `[1]` + DataOut 密码字节。

## 5. 内容传送模式（Contents Transfer）

- 请求：`SDIO_SetContentsTransferMode (0x9212)`，参数 `[selectType, mode, additionalInfo]`：
  - `selectType`：`1 = Camera`，`2 = RemoteDevice`
  - `mode`：`0 = OFF`，`1 = ON`
  - `additionalInfo`：`0 = None`，`1 = ExecutedCancel`
- 确认方式：事件 `0xC20D` 或属性 `0xD295 Contents Transfer Enable Status`；客户端超时约 5s。
- 只有在模式生效后才可可靠枚举卡内对象；`0xD295`（`docs/A7C_CAPABILITY.md` §1.4）与 `0xC20D` 的事件参数以实测为准。

## 6. 辅助接口与结构

### 6.1 其它辅助流

| 接口 | 触发 / 流程 | 载荷摘要 |
|---|---|---|
| Caution 提示 | `0xC204` 事件 → `SDIO_GetCautionInfo (0x920A) [id]` | `u16 type, u16 layout, u16 language` + 5 个 UTF-8 字符串 |
| 显示字符串表 | `0xC20F` 事件 → `SDIO_GetDisplayStringList (0x9215) [type]`（`All=0`） | `u32 skip, u32 offset` → 跳至 offset 后 `u16 listCount`，每项 `u32 listType, u16 dataType, u16 itemCount + (value + u16 utf8Len + UTF-8)` |
| 对焦标尺 | `0xC207` 事件 → `SDIO_GetFocalMarkerInfo (0x920D)` | `u8 unitType`（`129 = "m"`）+ `u32 count` + `count × (u16 labelName + u16 position + u16 resolution)`；`labelName=65534` 表示 `∞` |

### 6.2 标准数据集结构

**DeviceInfoDataset（`0x1001` 响应）**

```
+0   u16 StorageID
+2   u32 PTPVersion
+6   u16 Extensions
+8   PTPString Manufacturer
     PTPString Model
     PTPString DeviceVersion
     PTPString SerialNumber
     u16 FunctionalMode
     5 × (u32 count + u16[])    // OperationsSupported, EventsSupported,
                                // DevicePropertiesSupported, CaptureFormats, ImageFormats
     PTPString Manufacturer
     PTPString Model
     PTPString DeviceVersion
     PTPString SerialNumber
```

**ObjectInfoDataset（`0x1008` 响应）**

```
+0   u32 storageID
+4   u16 format
+6   u16 protectionStatus
+8   u32 compressedSize
+12  u16 thumbFormat
+14  u32 thumbSize
+18  u32 thumbWidth
+22  u32 thumbHeight
+26  u32 imageWidth
+30  u32 imageHeight
+34  u32 bitDepth
+38  u32 parentObject
+42  u16 associationType
+44  u32 associationDesc
+48  u32 sequenceNumber
+52  PTPString filename
     PTPString captureDate
     PTPString modificationDate
     PTPString keywords
```

**ObjectPropDescDataset（`0x9802` 响应）**

```
+0   u16 objectPropCode
+2   u16 dataType
+4   u8  getSet
+5   defaultValue（按 dataType）
+..  u32 groupCode
+..  u8  formFlag
     随后按 formFlag 追加：Range / Enumeration / FixedLengthArray / RegularExpression / ByteArray
```
