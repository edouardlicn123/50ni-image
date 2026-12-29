# 01 · 回放 Fixture 格式（JSONL v1）与脱敏约定

> 状态：v1，2026-12-28 定稿（D13）。生产工具：[`tools/redact.py`](../../tools/README.md)、[`tools/pcap2fixture.py`](../../tools/README.md)；
> 消费方：`packages/protocol_replay`（M0-4 回放引擎，回放语义与匹配规则见 [`02-replay-engine.md`](02-replay-engine.md)）与 `dart test` 回放用例。
> 如果格式需要**破坏性**调整：提升 `version`，并在 `devdocs/PROGRESS.md` 记一条决策。

## 1. 文件形态

- UTF-8 文本，**每行一个 JSON 对象**（无 BOM、无外层数组；行内无多行字符串）。
- 第 1 行是 `kind = "header"` 的头记录；其后每行是一条 `kind = "packet"` 的 PTP/IP 包记录，按抓包时间升序、`seq` 从 1 连续递增。
- 文件命名：`packages/protocol_replay/test/fixtures/<name>.jsonl`；`<name>` 与头记录 `name` 一致。
- 真实抓包转出的 fixture 与合成 fixture 用头记录 `synthetic` 区分，**不得**把合成数据标成实测数据。

一个 fixture 对应一次抓包的**全部 PTP/IP 流量**（命令通道 + 事件通道，双向）。

## 2. 头记录

```json
{"kind":"header","format":"50ni-fixture","version":1,"name":"synthetic_handshake","synthetic":true,"packets":33,"channels":{"cmd":28,"event":5}}
```

| 字段 | 类型 | 含义 |
|---|---|---|
| `kind` | string | 固定 `"header"` |
| `format` | string | 固定 `"50ni-fixture"` |
| `version` | int | 格式版本，当前 `1` |
| `name` | string | fixture 名（通常等于文件名去掉 `.jsonl`） |
| `synthetic` | bool | `true` = 合成抓包生成，非真机数据 |
| `packets` | int | 后续 `kind=packet` 记录条数 |
| `channels` | object | 各连接（`conn`）的包数统计，如 `{"cmd":28,"event":5}` |

## 3. 包记录

公共字段：

```json
{"kind":"packet","seq":7,"t":0.09,"conn":"cmd","dir":"c2s","type":6,"typeName":"OperationRequest","len":26,"payloadLen":18,"phase":1,"op":37392,"opName":"SDIO_OpenSession","tid":1,"params":[1,0],"hex":"010000001092010000000100000000000000"}
```

| 字段 | 类型 | 含义 |
|---|---|---|
| `kind` | string | 固定 `"packet"` |
| `seq` | int | 全局序号，1 起连续，按时间排序 |
| `t` | number | 相对抓包首个 PTP/IP 包的秒数（6 位小数） |
| `conn` | string | 连接角色：`cmd`（命令通道）/ `event`（事件通道）；同角色多条连接时追加 `-2`、`-3` |
| `dir` | string | `c2s`（客户端 → 相机）/ `s2c`（相机 → 客户端） |
| `type` | int | PTP/IP 包类型 1..14 |
| `typeName` | string | 包类型名（见 §4） |
| `len` | int | 线上包总长（含 8 字节头） |
| `payloadLen` | int | 载荷字节数（`len - 8`，截断前） |
| `trunc` | bool | 仅当 `Data`/`EndData` 载荷被截断时出现，见 §5 |
| `hex` | string | 载荷的小写十六进制（不含 8 字节头）；截断时只含前缀 |

“连接角色判定”：同一客户端端口对应一条 TCP 连接；该流程客户端发过 type 3（`InitEventRequest`）即为 `event`，否则为 `cmd`。

`hex` 是**权威字节**：回放引擎按 `type` 与 `hex` 即可还原线上包（头部 `length`/`type` 由 `len` 与 `type` 得到，无需重复存储）。其余语义字段只是便于阅读与断言，不替代 `hex`。

### 3.1 各包类型的附加字段（尽力解码，载荷过短则缺省）

| type | 名称 | 附加字段 |
|---|---|---|
| 1 | InitCommandRequest | `guid`（UUID 文本）、`friendlyName`、`version` |
| 2 | InitCommandAck | `connectionNumber`、`guid`、`friendlyName`、`version` |
| 3 | InitEventRequest | `connectionNumber` |
| 4 | InitEventAck | — |
| 5 | InitFail | `reason` |
| 6 | OperationRequest | `phase`（0/1/2）、`op`、`opName`、`tid`、`params`（u32 数组） |
| 7 | OperationResponse | `response`、`responseName`、`tid`、`params`（u32 数组） |
| 8 | Event | `event`、`eventName`、`tid`、`params`（u32 数组） |
| 9 | StartData | `tid`、`total`（u64 数据总长） |
| 10 | Data | `tid`、`dataLen`（载荷中数据部分长度，截断前） |
| 12 | EndData | `tid`、`dataLen`（截断前） |
| 13 / 14 | ProbeRequest / ProbeResponse | — |
| 11 | Cancel | —（定义未使用） |

`op` / `response` / `event` 的数值表在 `tools/ptpip.py`（`OP_NAMES`、`RESPONSE_NAMES`、`EVENT_NAMES`），只收协议文档中出现的码；未知码显示为 `0xXXXX`。

## 4. 包类型表（同 `tools/ptpip.py`）

| 值 | 名称 | 值 | 名称 |
|---|---|---|---|
| 1 | InitCommandRequest | 8 | Event |
| 2 | InitCommandAck | 9 | StartData |
| 3 | InitEventRequest | 10 | Data |
| 4 | InitEventAck | 11 | Cancel |
| 5 | InitFail | 12 | EndData |
| 6 | OperationRequest | 13 | ProbeRequest |
| 7 | OperationResponse | 14 | ProbeResponse |

## 5. 截断规则（控制 fixture 体积）

- 仅作用于 type 10（`Data`）与 type 12（`EndData`）：载荷超过 `--max-data-bytes`（默认 256 字节）时，`hex` 只保留前 `--max-data-bytes` 字节，记录加 `"trunc":true`。
- `len`、`payloadLen`、`dataLen` 仍是**截断前**的真实值；`payloadLen = len - 8`，对 Data/EndData 有 `payloadLen = 4 + dataLen`。
- 需要完整字节（例如要比对某次下载的完整 JPEG 校验和）时用 `--max-data-bytes 0` 重新转换；默认截断不影响回放引擎验证分帧、分片、偏移与状态机。
- `StartData.total` 与逐包 `dataLen` 一致，回放引擎可据此判断流是否完整。

## 6. 脱敏约定（fixture 中只允许出现占位值）

真实抓包必须先经 `tools/redact.py`；`tools/pcap2fixture.py` 写入前会再次校验，不通过则拒绝写出（退出码 2）。fixture 中**不得**出现：

- 相机序列号、`X_MacAddress`、真实 GUID、家目录用户名路径、原始 pcap。

占位值（`redact.py` 统一生成）：

| 项 | 占位 |
|---|---|
| 客户端 GUID | `00000000-0000-0000-0000-000000000001` |
| 相机 GUID | `00000000-0000-0000-0000-000000000002` |
| FriendlyName | `client` + 若干 `x` / `camera` + 若干 `x`（保持原字符数） |
| DeviceInfo 序列号 | 每字符 `x`（保持字符数，`UnitCount` 字节不变） |
| 文本 MAC | `00:00:00:00:00:00` |
| 文本 UUID | 全 0 UUID |
| XML 隐私标签值 / 路径用户名 / 字面量 | 逐字符 `x`（XML 中空白保留） |

合成 fixture（`synthetic_handshake.jsonl`）同样走同一条流水线生成，只是源数据本来就是假的（`synth_capture.py`）。

## 7. 现有 fixture

| 文件 | 来源 | 内容 |
|---|---|---|
| `packages/protocol_replay/test/fixtures/synthetic_handshake.jsonl` | `tools/synth_capture.py`（`synthetic=true`） | 完整握手：Init 命令/事件、Probe、SDIO_OpenSession、SDIO_Connect×3、SDIO_GetExtDeviceInfo、GetDeviceInfo（跨 TCP 分段）、GetStorageIDs、0xC203 事件 + GetAllExtDevicePropInfo；33 个 PTP/IP 包（cmd 28 / event 5） |
| 真实抓包 fixture ×3（待 M0-2/B3） | 用户抓包 → `redact.py` → `pcap2fixture.py` | 握手全序列 / 拍+录 / 下载 |

## 8. 兼容性约定

- 新增记录字段或新包类型的附加字段：**不**提升 `version`（消费方忽略未知字段）。
- 删除/改名字段、改变 `hex` 语义、改变排序规则：提升 `version`。
- 回放引擎必须容忍：未知附加字段、未知 `opName`/`responseName`/`eventName`（含 `0xXXXX`）、`trunc=true`、`channels` 里多于 `cmd`/`event` 的角色名。
