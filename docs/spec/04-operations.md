# 04 · 操作码与特殊对象句柄

> 状态：草案 v1（2026-12-29）
> 依据：ISO 15740 / MTP 公开规范；A7C 参考机固件 2.02 第三方抓包 `reference-2026-11`；官方 App 协议行为观察。
> 索引：[README.md](README.md)

## 1. 标准 PTP 操作（0x1000 段）

| 码 | 名称 | 参数 / 载荷 | 用途 |
|---|---|---|---|
| `0x1001` | GetDeviceInfo | 无 | DataIn 返回 DeviceInfo 数据集（A7C 2.03 实测 303 字节：`manufacturer=Sony Corporation`、`model=ILCE-7C`、`deviceVersion=2.03`、31 项操作、15 项事件、标准 `devicePropertiesSupported` 为空；`operationsSupported` 含 `0x9215` 才启用显示字符串） |
| `0x1002` | OpenSession | `[1]` | 标准会话打开（非 MTP 路径） |
| `0x1003` | CloseSession | 无 | 关闭会话 |
| `0x1004` | GetStorageIDs | 无 | DataIn：`u32 count + count × u32 StorageID` |
| `0x1005` | GetStorageInfo | `[storageId]` | 枚举定义；V1 未使用 |
| `0x1006` | GetNumObjects | — | 枚举定义；V1 未使用 |
| `0x1007` | GetObjectHandles | `[storageId, 0, assocHandle]` | DataIn：`u32 count + count × u32 handle` |
| `0x1008` | GetObjectInfo | `[objectHandle]` | DataIn：标准 ObjectInfo 数据集（见 [07](07-liveview-and-media.md) §6） |
| `0x1009` | GetObject | `[objectHandle]` | DataIn 原始对象字节；特殊句柄见 §4 |
| `0x100A` | GetThumb | `[objectHandle]` | DataIn JPEG 缩略图 |
| `0x100D` | SendObject | `[objectHandle]` + DataOut | 整文件回传（设置文件） |
| `0x101B` | GetPartialObject | `[handle, offsetLo, size]` | 分片下载（A7C 客户端步长 1 MB；常见实现 512 KB） |

> 删除：标准 PTP `DeleteObject (0x100B)` 在 A7C 的 Wi-Fi 链路上是否被接受**待实测**（B2 #3）。据官方 App 行为观察，A7C 的 MTP 传输链未暴露删除入口（见 `docs/A7C_CAPABILITY.md` §1.4）。

## 2. Sony SDIO 扩展（0x9200 段）

| 码 | 名称 | 参数 / 载荷 | 用途 |
|---|---|---|---|
| `0x9201` | SDIO_Connect | `[phase{1,2,3}, 0, 0]` | 初始化三阶段握手 |
| `0x9202` | SDIO_GetExtDeviceInfo | `[300]` | 返回支持的 `DevicePropCode[]` + `ControlCode[]` |
| `0x9205` | SDIO_SetExtDevicePropValue | `[devicePropCode]` + DataOut 值 | 写相机设置 |
| `0x9207` | SDIO_ControlDevice | `[controlCode]` + DataOut 值 | 按键 / 变焦 / 触控等控制（见 [06](06-events-and-controls.md)） |
| `0x9209` | SDIO_GetAllExtDevicePropInfo | `[0 全量 / 1 变更]` | 批量读设备属性数据集（见 [05](05-device-properties.md)） |
| `0x920A` | SDIO_GetCautionInfo | `[cautionInfoId]` | 读警告/提示文案 |
| `0x920B` | SDIO_RequestInhibitReason | — | 枚举定义 |
| `0x920C` | SDIO_FreeObjectHandle | 无 | 释放对象句柄 |
| `0x920D` | SDIO_GetFocalMarkerInfo | 无 | 读对焦标尺信息 |
| `0x920F` | SDIO_SetFtpSettingFilePassword | `[1]` + DataOut 密码 | FTP 设置文件密码 |
| `0x9210` | SDIO_OpenSession | `[1, functionMode]` | MTP 模式会话打开（`0` 遥控 / `1` 内容传输） |
| `0x9211` | SDIO_GetPartialLargeObject | `[handle, offLo, offHi, 0x300000]` | 大文件 3 MB 分片下载 |
| `0x9212` | SDIO_SetContentsTransferMode | `[selectType, mode, additionalInfo]` | 切换内容传送模式（见 [07](07-liveview-and-media.md) §5） |
| `0x9213` | SDIO_GetDeviceLog | — | 枚举定义 |
| `0x9215` | SDIO_GetDisplayStringList | `[displayStringListType]` | 读显示字符串表 |
| `0x9219` | SDIO_GetPartialLargeObjectForShortVideos | `[handle, offLo, offHi, size, isLastSplit]` | 短视频分片下载 |
| `0x923B` | Sony RemoteTransfer: GetCapturedDateList | `[slot]` | 返回 `i32 count + count × i64 UTC ms` 时间戳列表（双卡 slot 1/2）。依据：公开开源项目 SonyCompanion 在 ILCE-6700 的实测记录；**A7C 待实测** |
| `0x923C` | Sony RemoteTransfer: GetContentsInfoList | `[afterLo, afterHi, 100, slot, 0]` | 返回 `0x90` 字节头 + `u32 contentCount` + 条目元数据（`fileId`/路径/格式/大小/32B UMID/媒体参数，跳过 `0xBA82` XML 边车）。依据同上；**A7C 待实测** |
| `0x923D` | Sony RemoteTransfer: GetContentsData | `[contentId, fileParam, offLo, offHi, sizeOrEndBit]` | 4 MB 分片流式取文件；**最后一片**大小与 `1<<31` 相或。依据同上；**A7C 待实测** |
| `0x923E` | Sony RemoteTransfer: GetContentsCompressedData | `[contentId, (slot<<24)\|fileId, type]` | 压缩预览：`type=1` 缩略图、`type=2` 约 1616×1080 大图。依据同上；**A7C 待实测** |

> 注：`0x920E` 在部分参考机初始化序列中出现（见 `docs/A7C_CAPABILITY.md` §1.2），名称与语义**待实测**。
> 注：`0x923B`–`0x923E` 为 RemoteTransfer 非阻塞传输路径（不发送 `0x9212`、相机保持可拍摄）；是否可用以 `GetDeviceInfo.operationsSupported` 是否同时含这 4 个操作码为准。A7C 2.03 的 31 个操作码列表尚未核对，评估见 `docs/REFERENCE_PROJECTS.md` §1.2、§4。

## 3. 对象属性操作（0x9800 段，MTP）

| 码 | 名称 | 参数 / 返回 |
|---|---|---|
| `0x9801` | GetObjectPropsSupported | `[objectFormatCode]` → `u32 count + u16[]` |
| `0x9802` | GetObjectPropDesc | `[objectPropCode, objectFormatCode]` → ObjectPropDesc 数据集 |
| `0x9803` | GetObjectPropValue | `[objectHandle, objectPropCode]` |
| `0x9805` | GetObjectPropList | 批量属性列表 |

## 4. 特殊对象句柄

| 句柄值 | 十进制度 | 名称 | 用途 |
|---|---|---|---|
| `0xFFFFC001` | -16383 | Still / PostView | 新拍照片的预览图（`GetObjectInfo` / `GetPartialObject`）；内容随最新拍摄变化 |
| `0xFFFFC002` | -16382 | LiveView | PTP 通道单帧取景（`GetObject [0xFFFFC002]`，见 [07](07-liveview-and-media.md) §2） |
| `0xFFFFC003` | -16381 | PostView | 枚举保留 |
| `0xFFFFC004` | -16380 | CameraSettingFile | 相机设置文件读写 |
| `0xFFFFC005` | -16379 | FtpSettingFile | FTP 设置文件读写 |

## 5. 操作码使用提示

- 写属性与按键属于**控制类事务**，失败不自动重试（避免重复触发快门/录像）。
- `SDIO_GetAllExtDevicePropInfo [1]` 通常在收到 `0xC203` 事件后调用（见 [06](06-events-and-controls.md)）。
- `GetPartialObject` 的 offset 入参天然支持断点续传：客户端记录已下载字节数，重连后从该 offset 继续。
