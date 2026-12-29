# 03 · 事务层、响应码与事件接收

> 状态：草案 v1（2026-12-29）
> 依据：ISO 15740 / MTP 公开规范；官方 App 协议行为观察；A7C 参考机抓包 `reference-2026-11`。待实测项见文内标注。
> 索引：[README.md](README.md)

## 1. 事务模型

- 客户端同一时刻只允许一个在途事务（相机侧串行处理）；事务按顺序排队执行。
- `TransactionID`（`tid`）从 `0` 或 `1` 开始自增，每个事务完成或失败后递增（**实测 fixture 中首个 SDIO 事务 tid=1**）。
- 请求包：`OperationRequest (type=6)`，载荷 `u32 dataPhase + u16 opCode + u32 tid + u32[N] params`。
- 响应包：`OperationResponse (type=7)`，载荷 `u16 responseCode + u32 tid + u32[0..5] params`。
- 校验响应的 `transactionId`；错配按 `InvalidTransactionID (0x2004)` 处理。

## 2. 三种数据相位

### 2.1 NoData / DataIn（`dataPhase = 0` 或 `1`）

```
C→H OperationRequest(dataPhase=1, op, tid, params)
H→C StartData(tid, totalDataLength)          （可选：无数据时直接到 OperationResponse）
H→C Data(tid, chunk)*
H→C EndData(tid, lastChunk)
H→C OperationResponse(0x2001 OK, tid)
```

- 收到 `StartData` 后记录 `totalDataLength`，循环接收 `Data` / `EndData`，累计字节数用于进度回调。
- `Data` / `EndData` 载荷：`u32 tid + bytes`；总数据长度应等于 `StartData.totalDataLength`（不一致按 `IncompleteTransfer 0x2007` 处理）。
- 未收到 `StartData` 而直接收到 `OperationResponse`：`0x2001 OK` 为成功，其余为失败。
- `EndData` 后继续等待 `OperationResponse` 作为事务终态。

### 2.2 DataOut（`dataPhase = 2`）

```
C→H OperationRequest(dataPhase=2, op, tid, params)
C→H StartData(tid, totalDataLength)
C→H EndData(tid, 全部数据)
H→C OperationResponse(tid)
```

- 官方 App 对 DataOut 采用**单条 `EndData` 承载全部数据**（不再分 `Data` 包）；大载荷是否始终被相机接受**待实测**（`SDIO_SetExtDevicePropValue`、`SDIO_GetAllExtDevicePropInfo` 初始化 blob 等）。
- DataOut 事务只等待 `OperationResponse`。

### 2.3 Cancel（type=11）

- 包类型已定义，未观察到实际使用；事务取消以超时或断开重连为主。

## 3. 超时与重试

| 项 | 值 / 规则 |
|---|---|
| 事务超时 | 30000ms；超时按失败处理，错误码对外映射 `DeviceBusy (0x2017)` |
| 超时后是否断开 | `OpenSession` / `CloseSession` / `SDIO_Connect` 之外的事务超时，应主动终止会话并重连（避免状态机悬挂） |
| 事务取消 | `0x201F TransactionCanceled` → 终止并重开握手（见 [02](02-handshake-and-initialization.md) §5） |
| 重试 | 仅对幂等/探测类事务重试；写属性、按键等控制类不自动重试 |

## 4. 事件接收

- 仅事件通道接收 `Event (type=8)` 包：`u16 eventCode + u32 transactionId + u32[0..3] params`。
- 事件**不是**事务响应：它可能与任意在途事务交错到达，必须在独立读循环中解析并投递，不能阻塞命令通道。
- 事件通道读循环只处理 `Event`；`ProbeRequest` 需回 `ProbeResponse`，`ProbeResponse` 用于保活确认。
- 事件分发按 `eventCode` 路由（见 [06](06-events-and-controls.md)）；典型链路：`0xC203` → 发送 `SDIO_GetAllExtDevicePropInfo [1]` 做增量属性刷新。

## 5. 响应码表

### 5.1 标准 PTP（0x2000 段）

| 码 | 名称 | 说明 |
|---|---|---|
| `0x2001` | OK | 成功 |
| `0x2002` | GeneralError | 一般错误 |
| `0x2003` | SessionNotOpen | 会话未打开 |
| `0x2004` | InvalidTransactionID | 事务号不匹配 |
| `0x2005` | OperationNotSupported | 操作不支持 |
| `0x2006` | ParameterNotSupported | 参数不支持 |
| `0x2007` | IncompleteTransfer | 数据传输不完整 |
| `0x2008` | InvalidStorageID | 存储 ID 无效 |
| `0x2009` | InvalidObjectHandle | 对象句柄无效 |
| `0x200A` | DevicePropNotSupported | 属性不支持 |
| `0x200B` | InvalidObjectFormatCode | 对象格式码无效 |
| `0x200C` | StoreFull | 存储已满 |
| `0x200D` | ObjectWriteProtected | 对象写保护 |
| `0x200E` | StoreReadOnly | 存储只读 |
| `0x2010` | NoThumbnailPresent | 无缩略图 |
| `0x2017` | DeviceBusy | 设备忙（也用于超时映射） |
| `0x201D` | InvalidParameter | 参数无效 |
| `0x201F` | TransactionCanceled | 事务取消 |

### 5.2 Sony 扩展与其它

| 码 | 名称 / 含义 | 说明 |
|---|---|---|
| `0xA101` | Sony 私有响应码：SDIO 连接阶段顺序不满足 | 实测（2.03）：未先调 `SDIO_GetExtDeviceInfo(300)` 就发 `SDIO_Connect(3,0,0)` 时返回；按序调用后返回 `0x2001` |
| `0xA102` | Sony 私有响应码（可重试） | 官方 App 按递增延迟重试（见 [02](02-handshake-and-initialization.md) §5） |
| `0xA103` | Sony 私有响应码 | 语义待实测 |
| `0xA803` | InvalidObjectPropValue | 对象属性值无效 |

> 完整 37 项响应码见 `packages/protocol` 的枚举表（M1 落地）；上表覆盖 V1 会用到的全部标准码与已知 Sony 扩展码。
