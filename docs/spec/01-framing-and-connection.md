# 01 · 分包、发现与连接

> 状态：草案 v1（2026-12-29）
> 依据：ISO 15740（PTP/IP）与 MTP 公开规范；A7C 参考机固件 2.02 第三方抓包 `reference-2026-11`；官方 App 协议行为观察。待实测项见文内标注。
> 索引：[README.md](README.md)

## 1. 协议栈总览

索尼相机与手机通过 **PTP/IP（Picture Transfer Protocol over IP，ISO 15740）** 通信，并叠加 Sony 私有扩展：

| 层 | 内容 |
|---|---|
| 传输 | TCP 15740，**两条连接**（命令通道 + 事件通道）；8 字节包头分帧 |
| 包 | 14 种包类型（Init / Operation / Data / Event / Probe） |
| 事务 | TransactionID 管理、DataOut/DataIn 相位、超时重试 |
| 扩展 | 操作码 `0x9200` 段（`SDIO_*`）、事件码 `0xC200` 段（`SDIE_*`）、设备属性 `0xD200` 段 |

- PTP/IP 端口：**15740/tcp**。
- 相机自建 SoftAP 时，网关通常为 `192.168.122.1`（客户端默认连网关）；经路由器/热点接入时地址由 DHCP 分配，**以实际发现结果为准**（待实测）。
- 设备发现与型号/固件信息走 HTTP（见 §2），与 PTP/IP 命令通道并行。
- 另有 LiveView HTTP 流（独立 TCP 连接），见 [07](07-liveview-and-media.md)。

## 2. 发现与设备描述（UPnP/SSDP + HTTP 64321）

A7C 在 `64321/tcp` 提供 HTTP 设备描述，SSDP 可发现 `DigitalImaging` 服务：

```
GET /dd.xml                 → <friendlyName>ILCE-7C</friendlyName>
                              <serviceType>urn:schemas-sony-com:service:DigitalImaging:1</serviceType>
                              <controlURL>/upnp/control/DigitalImaging</controlURL>
GET /DigitalImagingDesc.xml → <X_ModelName>ILCE-7C</X_ModelName>
                              <X_FirmwareVersion>2.02</X_FirmwareVersion>
                              <X_Category>ILCE</X_Category>
                              <X_ServerType>Control with Smartphone</X_ServerType>
                              <X_MacAddress>…</X_MacAddress>
                              <X_PTP_Versions>3.00</X_PTP_Versions>
                              <X_PTP_PairingNecessity>Necessary</X_PTP_PairingNecessity>
```

- `X_PTP_Versions` 非空 → 该机支持 PTP/IP 遥控路径。
- `X_PTP_PairingNecessity`：`Unknown / Necessary / Unnecessary`；参考机 2.02 为 `Necessary`（需要 GUID 配对，见 [02](02-handshake-and-initialization.md) §4），**用户本机 2.03 实测为 `Unnecessary`**（2026-12-29，手机直连相机 AP 访问 `http://192.168.122.1:64321/DigitalImagingDesc.xml`；同次读到 `X_PTP_Versions=3.00`、`X_ServerType=Control with Smartphone`）。该字段随固件/状态变化，客户端应以设备描述实际值为准并做兜底。
- A7C 没有 `X_SSH_Support` 字段，全流程无 22 端口连接 → **不需要 SSH**（该特性只属于其它机型）。
- 设备描述里的 `X_MacAddress`、`friendlyName` 等属于隐私字段，抓包入库前须脱敏（见 `tools/README.md`）。

## 3. 连接拓扑

```
客户端                                     相机 (15740/tcp)
  |-- TCP #1 命令通道 ------------------------>|
  |   InitCommandRequest → InitCommandAck    |
  |   OperationRequest / Data / Response ... |
  |-- TCP #2 事件通道 ------------------------>|
  |   InitEventRequest(connectionNumber) → Ack|
  |   Event / ProbeRequest / ProbeResponse <- |
```

- 两条连接**都**发 8 字节包头，分帧规则一致。
- 命令通道承载全部事务（Operation 请求/响应/数据）；事件通道只承载 `Event`、`ProbeRequest`、`ProbeResponse`。
- 事件通道未建立或未监听时，相机事件会丢失；建立顺序与保活见 [02](02-handshake-and-initialization.md)。

## 4. 通用包头（8 字节，LE）

```
+0  u32  length      总长度（含 8 字节头）
+4  u32  packetType  包类型（见 §5）
+8  ...  payload
```

- `length` 最小为 8（无载荷的 Probe 包）。
- 接收方按 `length - 8` 读取载荷；TCP 是字节流，需处理拆包/粘包（跨多次 `recv` 拼出完整包）。

## 5. 包类型表

| 值 | 名称 | 载荷结构（包头之后，LE） |
|---|---|---|
| 1 | InitCommandRequest | `GUID(16B) + UTF-16LE 名称 + u16 0x0000 + u32 协议版本` |
| 2 | InitCommandAck | `u32 connectionNumber + GUID(16B) + UTF-16LE 名称 + u32 协议版本` |
| 3 | InitEventRequest | `u32 connectionNumber` |
| 4 | InitEventAck | 空（或保留字节） |
| 5 | InitFail | `u32 reason`（见 [02](02-handshake-and-initialization.md) §2） |
| 6 | OperationRequest | `u32 dataPhase + u16 opCode + u32 transactionId + u32[N] 参数` |
| 7 | OperationResponse | `u16 responseCode + u32 transactionId + u32[0..5] 参数` |
| 8 | Event | `u16 eventCode + u32 transactionId + u32[0..3] 参数` |
| 9 | StartData | `u32 transactionId + u64 totalDataLength` |
| 10 | Data | `u32 transactionId + bytes` |
| 11 | Cancel | 已定义未使用 |
| 12 | EndData | `u32 transactionId + bytes` |
| 13 | ProbeRequest | 空（总长 8B） |
| 14 | ProbeResponse | 空（总长 8B） |

- 协议版本常量：`0x00010000`。
- `InitCommandRequest` 的 FriendlyName 常带 2 字节 `0x0000` 终止符；`InitCommandAck` 的名称通常不带终止符——解析时以包长为准。
- `dataPhase`（`DataPhaseInfo`）：`0 Unknown / 1 NoDataOrDataIn / 2 DataOut`。

## 6. 通用编码约定

| 类型 | 编码 |
|---|---|
| `PTPString` | `u8 n` + `n` 个 UTF-16LE 字符（`2n` 字节）；Sony 扩展字段中常见“UTF-16LE + `0x0000` 结尾”的变体 |
| 数组 | `u32 count` + `count` 个元素（元素宽度按字段类型） |
| GUID | 16 字节原始字节；客户端生成并持久化，首次配对是否被接受见 [02](02-handshake-and-initialization.md) §4 |
| 字节序 | 全栈小端序 |

## 7. 与公开 PTP/IP 的差异提示

- Sony 初始化不是标准 `OpenSession` 一条了事，而是 `OpenSession`/`SDIO_OpenSession` + `SDIO_Connect ×3` 的多步握手（见 [02](02-handshake-and-initialization.md) §3）。
- 设备属性读取用私有批量接口 `SDIO_GetAllExtDevicePropInfo`，不是逐条 `GetDevicePropValue`（见 [05](05-device-properties.md)）。
- 快门/录像/变焦等控制用 `SDIO_ControlDevice`（DataOut），见 [06](06-events-and-controls.md)。
- 新拍预览图（PostView）与单帧 LiveView 走**特殊对象句柄** `0xFFFFC001` / `0xFFFFC002`（见 [04](04-operations.md) §4、[07](07-liveview-and-media.md)）。
