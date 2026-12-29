# 02 · 握手与会话初始化

> 状态：草案 v1（2026-12-29）
> 依据：ISO 15740（PTP/IP）公开规范；A7C 参考机固件 2.02 第三方抓包 `reference-2026-11`；官方 App 协议行为观察。待实测项见文内标注。
> 索引：[README.md](README.md)

## 1. 连接建立时序

```
客户端                                                  相机 (15740/tcp)
  |-- TCP #1 (命令通道) ----------------------------------->|
  |-- InitCommandRequest (type=1) ------------------------>|
  |    GUID(16B) + 名称 + 0x0000 + u32 0x00010000          |
  |<-- InitCommandAck (type=2) ----------------------------|
  |    u32 connectionNumber + GUID(16B) + 名称 + u32 版本   |
  |                                                        |
  |-- TCP #2 (事件通道) ----------------------------------->|
  |-- InitEventRequest (type=3): u32 connectionNumber ---->|
  |<-- InitEventAck (type=4) ------------------------------|
  |                                                        |
  |<-> ProbeRequest (13) / ProbeResponse (14)  - - - - - - |  保活：连接后约 1s 开始；
  |                                                        |  10s 无响应则断开重连
  |-- OpenSession [1] 或 SDIO_OpenSession [1, functionMode]|
  |-- SDIO_Connect [1,0,0] ------------------------------->|
  |-- SDIO_Connect [2,0,0] ------------------------------->|
  |-- SDIO_GetExtDeviceInfo [300] ------------------------>|
  |<-- DataIn: 支持的 DevicePropCode[] + ControlCode[] ----|
  |-- SDIO_Connect [3,0,0] ------------------------------->|
  |== 初始化完成 ==========================================|
```

- 命令通道失败重试最多 3 次，间隔 1000ms。
- 初始化连续失败超过 7 次应放弃并上报错误。
- `InitCommandAck` 中的 `connectionNumber` 用于事件通道的 `InitEventRequest`；同一会话内两条连接必须成对建立。

## 2. 握手包细节

### 2.1 InitCommandRequest（type=1）

| 字段 | 类型 | 说明 |
|---|---|---|
| InitiatorGUID | 16B | 客户端 GUID；须持久化，重连复用 |
| FriendlyName | UTF-16LE + `u16 0x0000` | 客户端显示名（设备列表可见） |
| ProtocolVersion | u32 | `0x00010000` |

### 2.2 InitCommandAck（type=2）

| 字段 | 类型 | 说明 |
|---|---|---|
| ConnectionNumber | u32 | 事件连接使用 |
| ResponderGUID | 16B | 相机 GUID |
| FriendlyName | UTF-16LE | 相机名称（A7C 为 `ILCE-7C`） |
| ProtocolVersion | u32 | 通常 `0x00010000` |

### 2.3 InitEventRequest（type=3）/ InitEventAck（type=4）

- `InitEventRequest` 载荷仅 `u32 connectionNumber`。
- `InitEventAck` 载荷为空（8 字节包）。

### 2.4 InitFail（type=5）

`u32 reason`：

| 值 | 名称 | 含义 |
|---|---|---|
| 0 | FailRejectedInitiator | 拒绝该发起方 |
| 1 | FailBusy | 相机忙 / 当前不可接受 |
| 2 | FailUnspecified | 未指定 |

> A7C 实测（参考机 2.02）：未配对客户端用随机 GUID 发 `InitCommandRequest` 会被拒，返回 `InitFail` 且 `reason=1`（连续 6 次全拒）；换用相机已记住的 GUID 立刻 `InitCommandAck`。**待实测**：本机固件、以及在相机菜单等待连接时是否会在屏幕上弹出确认提示。

## 3. 会话初始化

### 3.1 两条路径

| 路径 | 首条会话请求 | 说明 |
|---|---|---|
| 标准 PTP | `OpenSession (0x1002)`，参数 `[1]` | 非 MTP / 通用模式 |
| MTP 扩展 | `SDIO_OpenSession (0x9210)`，参数 `[1, functionMode]` | 索尼扩展；`functionMode`：`0 = REMOTE_CONTROL_MODE`（遥控拍摄），`1 = CONTENTS_TRANSFER_MODE`（内容传输） |

选择依据见 `docs/A7C_CAPABILITY.md` §2（两种模式互斥，能力不同）。

### 3.2 SDIO 连接三阶段

| 步骤 | 请求 | 参数 | 说明 |
|---|---|---|---|
| 1 | `SDIO_Connect (0x9201)` | `[1, 0, 0]` | 阶段 1 |
| 2 | `SDIO_Connect (0x9201)` | `[2, 0, 0]` | 阶段 2 |
| 2.5 | `SDIO_GetExtDeviceInfo (0x9202)` | `[300]` | DataIn 返回支持的属性码与控制码清单（两个数组） |
| 3 | `SDIO_Connect (0x9201)` | `[3, 0, 0]` | 阶段 3，之后初始化完成 |

- `SDIO_GetExtDeviceInfo` 的 DataIn 载荷为「支持的 `DevicePropCode` 列表 + 支持的 `ControlCode` 列表」（具体计数/编码以实测 fixture 为准，**待实测**）。
- A7C 参考机 2.02 抓包中的顺序与参数量存在差异（`OpenSession` 后先连 `SDIO_Connect 1/2`，其间有 `GetDeviceInfo 0x1001` 与两次 `GetExtDeviceInfo`，随后 `SDIO_Connect 3`、`GetDeviceInfo`/`GetAllExtDevicePropInfo`），实现时须以本项目实测抓包对时序与长度做校验。
- 初始化完成后可调用 `SDIO_GetAllExtDevicePropInfo [0]` 拉取全部属性初值（见 [05](05-device-properties.md)）。

### 3.3 会话结束

- 发送 `CloseSession (0x1003)`，然后关闭事件通道与命令通道 TCP。
- 相机可能主动发 `ProbeRequest`；客户端必须应答 `ProbeResponse`（与相机侧保活对称）。

## 4. 配对（GUID 绑定）

- A7C 设备描述声明 `X_PTP_PairingNecessity=Necessary`：相机按 **GUID** 记住已配对客户端，不认识或已从相机删除的 GUID 会收到 `InitFail`。
- 这决定产品上的两条路：
  1. 若能通过相机菜单/屏幕确认把新 GUID 加入白名单 → App 内引导首次配对（首选，开源 App 独立可用）；
  2. 若只能由官方 App 完成配对（例如相机只在官方 App 连接时弹出确认）→ 第三方只能复用已配对 GUID（**不可行/不合规**，不得读取或导入官方 App 数据），须改为 USB 优先或用其它合法路径。
- **待实测（B2 #1）**：全新手机 + 随机 GUID 在相机「使用智能手机控制 → 连接」状态下能否配对、相机是否弹出允许确认。结论回填 `docs/A7C_CAPABILITY.md` §5。

## 5. 错误与重连策略

| 情况 | 处理 |
|---|---|
| 命令连接失败 | 重试最多 3 次，间隔 1s；仍失败则报错重来 |
| 初始化失败计数 > 7 | 终止流程，向 UI 报可读错误 |
| 响应码 `0x201F TransactionCanceled` | 终止当前会话并重新发起握手（重建两条连接） |
| 响应码 `0xA102`（Sony 私有） | 按可重试处理：第 n 次重试延迟 `n × 1000ms` |
| 事务超时（30s） | 见 [03](03-transactions-and-events.md) §2.4 |
| Probe 10s 无响应 | 断开两条连接并按重连流程处理 |
