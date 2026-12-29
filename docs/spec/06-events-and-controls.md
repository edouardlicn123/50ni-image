# 06 · 事件与控制码（遥控）

> 状态：草案 v1（2026-12-29）
> 依据：官方 App 协议行为观察；A7C 参考机固件 2.02 第三方抓包 `reference-2026-11`；ISO 15740 公开规范。
> 索引：[README.md](README.md)

## 1. 事件码表（事件通道）

`Event (type=8)` 载荷：`u16 eventCode + u32 transactionId + u32[0..3] 参数`。

| 码 | 名称 | 语义 / 客户端动作 |
|---|---|---|
| `0x4004` | StoreAdded | 存储介质增加（刷新存储列表） |
| `0x4005` | StoreRemoved | 存储介质移除 |
| `0x4008` | DeviceInfoChanged | 设备信息变化（重读 DeviceInfo） |
| `0x400D` | CaptureComplete | 拍摄完成（**待实测**：官方 App 未注册监听，主要靠属性变化感知） |
| `0xC203` | SDIE_ObjectPropChanged | 设备属性变化 → 调 `SDIO_GetAllExtDevicePropInfo [1]` 刷新 |
| `0xC204` | SDIE_Caution | 相机提示/警告 → 调 `SDIO_GetCautionInfo [params[1]]` 取文案 |
| `0xC207` | SDIE_FocalMarkerInfoChanged | 对焦标尺变化 → 调 `SDIO_GetFocalMarkerInfo` |
| `0xC209` | SDIE_CameraSettingReadResult | 相机设置文件读取结果（结果码映射见 [07](07-liveview-and-media.md) §4） |
| `0xC20A` | SDIE_FTPSettingReadResult | FTP 设置文件读取结果 |
| `0xC20D` | SDIE_ContentsTransferEvent | 内容传送模式切换完成 |
| `0xC20F` | SDIE_DisplayListChangedEvent | 显示字符串表变化 → 调 `SDIO_GetDisplayStringList`（需 `0x9215` 支持） |

- 事件通道同时还会收到/发送 `ProbeRequest` / `ProbeResponse`（保活，见 [02](02-handshake-and-initialization.md)）。
- 事件不是同步响应：客户端收到事件后通常发起一个普通事务（如 `0x9209 [1]`）完成刷新。A7C 2.03 实测主动事件（如初始化阶段的 `0xC203`）`transactionId` 为 `0xFFFFFFFF`、`params=[0]`。

## 2. `SDIO_ControlDevice (0x9207)`

- `OperationRequest`：`dataPhase = 2 (DataOut)`，`params = [EnumControlCode]`。
- `DataOut` 载荷为控制值，宽度由控制码决定：

| 控制码类别 | 载荷宽度 | 典型控制码 |
|---|---|---|
| Button / Notch 类按钮与步进 | `u16 LE` | S1/S2/AEL/AFL/MovieRec、FocusStepNear/Far 等 |
| 方向 / 单字节量 | `u8` | ProgramShift、ZoomOperation 方向 |
| 坐标类 | `u32 LE` | AFAreaPosition、RemoteTouchOperation |
| 无参触发类 | 0 字节 | WhiteBalanceInitialization、HighResolutionSSAdjust 等 |

> 精确的「控制码 → 宽度」对照以 M1 枚举表为准；V1 主要用到的控制码见 §3 加粗项，均为 `u16 LE` 或 `u8`。

### 2.1 控制值（EnumControlValue）

| 动作 | 值 | 说明 |
|---|---|---|
| Up / Plus | `+1` | 释放、加方向 |
| Down | `+2` | 按下 |
| Minus | `-1`（`0xFFFFFFFF`） | 减方向 |
| Stop | `0` | 停止（变焦/对焦等） |
| Far | `+2` | 对焦向远 |
| Near | `-2`（`0xFFFFFFFE`） | 对焦向近 |

### 2.2 按下 / 释放模式

- 快门：半按 `S1Button (0xD2C1)` 发 `Down (+2)`；释放发 `Up (+1)`。
- 全按拍摄：`S2Button (0xD2C2)` 发 `Down (+2)` 后立即发 `Up (+1)`，随后释放 `S1`。参考实现（SonyCompanion `triggerShutter`）的间隔为 S1↓ → 160ms → S2↓ → 80ms → S2↑ → 40ms → S1↑ → 60ms；`RequestOneShooting (0xD2C7)` 的发送值与 A7C 是否可用**待实测**。
- 录像：`MovieRecButton (0xD2C8)` 用 Down/Up 切换（参考实现 80ms 按/80ms 停）；录制状态以 `0xD21D Movie Recording State`（`Range 0..2`，0=未录制，非 0 暂按录制中）与事件为准（**待实测** B2 #4）；`0xD261 Recording Time` 为录制秒数。
- 变焦：`ZoomOperation (0xD2DD)` 发方向值，停止发 `Stop (0)`；或 `NearFar (0xD2D1)`。
- 对焦步进：`FocusStepNear (0xD2D7)` / `FocusStepFar (0xD2D8)`。

## 3. 控制码表（31 项）

| 码 | 名称 | 码 | 名称 |
|---|---|---|---|
| `0xD2C1` | **S1Button**（半按快门） | `0xD2D7` | FocusStepNear |
| `0xD2C2` | **S2Button**（全按快门） | `0xD2D8` | FocusStepFar |
| `0xD2C3` | AELButton | `0xD2D9` | AWBLButton |
| `0xD2C4` | AFLButton | `0xD2DA` | ProgramShift |
| `0xD2C7` | RequestOneShooting | `0xD2DB` | WhiteBalanceInitialization |
| `0xD2C8` | **MovieRecButton** | `0xD2DC` | AFAreaPosition |
| `0xD2C9` | FELButton | `0xD2DD` | **ZoomOperation** |
| `0xD2CD` | RemoteKey Up | `0xD2E3` | HighResolutionSSAdjust |
| `0xD2CE` | RemoteKey Down | `0xD2E4` | RemoteTouchOperation |
| `0xD2CF` | RemoteKey Left | `0xD2E5` | RemoteTouchCancel |
| `0xD2D0` | RemoteKey Right | `0xD2E8` | WiFiPowerOff |
| `0xD2D1` | **NearFar** | `0xD2F0` | HighResolutionSSAdjustInIntegralMultiples |
| `0xD2D2` | AFMFHold | `0xD2F1` | FlickerScan |
| `0xD2D3` | CancelPixelShiftShooting | `0xD2D4` | PixelShiftShootingMode |
| `0xD2D5` | HFRStandby | `0xD2D6` | HFRRecordingCancel |

## 4. 典型控制链路

```
按快门（S1 Down / S2 Down+Up / S1 Up）
  → SDIO_ControlDevice(0x9207, DataOut, [0xD2C2], u16(2))
  → OperationResponse 0x2001
  → 事件 0xC203（属性变化）
  → SDIO_GetAllExtDevicePropInfo [1] 刷新
  → ShootingFileInfo(0xD215) bit15 就绪 → PostView 拉预览图（0xFFFFC001）
  → 拍摄模式/曝光参数随属性刷新更新 UI
```

- 控制类事务失败**不自动重试**，避免重复触发快门/录像。
- 收到 `0xC203` 后如属性刷新过于频繁，应按 UI 可见项节流（A7C 的 Wi-Fi 带宽有限，见 `docs/A7C_CAPABILITY.md` §1.3）。
