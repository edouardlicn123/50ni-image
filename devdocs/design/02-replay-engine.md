# 02 · 回放引擎（`packages/protocol_replay`）

> 状态：M0-4 落地，2026-12-29（D14）。
> 输入：`devdocs/design/01-fixture-format.md`（JSONL v1，D13）。
> 对应代码：`packages/protocol/lib/src/transport/transport.dart`、`packages/protocol_replay/lib/src/`。
> 验收用例：`packages/protocol_replay/test/replay_handshake_test.dart`（用 `synthetic_handshake.jsonl` 重放完整握手）。

## 1. 组成

| 位置 | 类型 | 职责 |
|---|---|---|
| `packages/protocol` | `Transport`（抽象接口） | 字节流通道：`connect()` / `send(Uint8List)` / `incoming: Stream<Uint8List>` / `close()`。真机用 `SocketTransport`（M1/M2），回放用 `ReplayTransport` |
| `packages/protocol_replay` | `Fixture` / `FixturePacket` / `FixtureHeader` | 解析并校验 JSONL v1；保留未知扩展字段；`FixturePacket.toWireBytes()` 复原 8 字节头 + 载荷 |
| 同上 | `ReplayCamera` | 脚本化假相机：持有 fixture 与全局游标，按顺序匹配客户端包并回放 `s2c` 记录 |
| 同上 | `ReplayTransport` | `Transport` 实现：客户端侧一条逻辑连接；字节流分帧后交给 `ReplayCamera`，把 `s2c` 记录作为 `incoming` 发出 |
| 同上 | 错误类型 | `FixtureFormatException`（文件不合规）、`ReplayException`（无法回放）、`ReplayMismatchException`（客户端包与脚本不符，继承 `ReplayException`） |

`protocol_replay` 只依赖 `protocol`（其中仅 `Transport`），不依赖 Flutter / 平台 API。

## 2. 回放语义

**客户端驱动、全局有序、无时间。** 回放不按 fixture 的 `t` 定时，也不并发；测试代码（或将来的 `CameraSession`）调用 `send` 推动流程：

1. `ReplayCamera(fixture)` 从 `seq = 1` 开始，维护全局游标 `cursor`（下一个未消费记录的下标）。
2. `camera.open('cmd')` / `camera.open('event')` 各返回一个 `ReplayTransport`；每个通道只能打开一次（多连接用 fixture 里的 `cmd-2` 等角色名）。
3. 客户端 `send` 的字节先按 PTP/IP 8 字节头（`u32 length` + `u32 type`，小端）分帧；支持：
   - **拆包**：一帧跨多次 `send`；
   - **粘包**：一次 `send` 含多帧（按顺序逐个处理）。
4. 每收到一个完整帧，`ReplayCamera` 先检查游标处是否是 `c2s`，要求 `conn` 与发送通道一致，再做语义匹配（§3）。
5. 匹配成功后游标前移，并把紧随其后的所有 `s2c` 记录（**不限通道**）依次写入对应通道的 `incoming` 队列，直到遇到下一条 `c2s`。
   - 这保证「一次请求的多包响应」（如 `StartData` + `Data` + `EndData` + `OperationResponse`）原子按序发出；
   - 也保证跨通道的主动事件按时序落在正确位置：合成 fixture 中 `0xC203` 事件（#29）位于 `GetStorageIDs` 响应（#28）之后、下一条请求（#30）之前，客户端会在发送 #30 之前从 event 通道收到它。
6. 每条通道是单订阅 `StreamController`，在监听前先缓存事件（因此测试可以先发请求、后读事件流）。

**匹配规则**（`ReplayMismatchException` 带可读原因）：

| 包类型 | 校验内容 |
|---|---|
| 任意 | `type` 必须与 fixture 记录相同 |
| 1 `InitCommandRequest` | 只校验类型：客户端 GUID/FriendlyName 可与脱敏占位值不同 |
| 3 `InitEventRequest` | 校验 `connectionNumber`（u32，须与 `InitCommandAck` 分配的一致） |
| 6 `OperationRequest` | 校验 `dataPhase`、`opCode`、`transactionId`、`params[]` 全部一致（参数或 tid 不同即报错） |
| 其他（如 13 `ProbeRequest`） | 载荷字节必须完全一致 |

> 选择严格 tid / params 校验：脚本回放的目标是「照抓包顺序驱动会话」，客户端行为与录制不一致时应立即暴露，而不是静默返回一个可能不匹配的响应。

## 3. 截断与兼容

- 解析层接受 `trunc: true` 的记录（`FixturePacket.trunc == true`，`payload` 只含前缀）。
- 但截断记录**无法按原字节回放**：若响应需要发出截断包，`toWireBytes()` 抛 `ReplayException`，提示用 `--max-data-bytes 0` 重新生成 fixture。
- 未知头字段/包字段保存在 `extra`，不影响解析（对应 fixture 格式 §8 的兼容约定）。
- fixture 结构错误（格式名、版本、`seq` 不连续、`payloadLen`/`len` 不一致、时间倒退、包数不符、非法 hex）由 `Fixture.parse` / `Fixture.fromFile` 抛 `FixtureFormatException`。
- `transport.close()` / `ReplayCamera.dispose()` 不等待单订阅 `StreamController.close()` 的 done future（无人监听时该 future 不会完成），避免测试挂死。

## 4. 用法

```dart
final fixture = Fixture.fromFile(File('test/fixtures/synthetic_handshake.jsonl'));
final camera = ReplayCamera(fixture);
final cmd = camera.open('cmd');
await cmd.connect();
final event = camera.open('event');
await event.connect();

await cmd.send(fixture.packetBySeq(1).toWireBytes()); // InitCommandRequest
final ack = await cmd.incoming.first; // InitCommandAck 的原始字节（需自行分帧）
await event.send(fixture.packetBySeq(3).toWireBytes()); // InitEventRequest
// ... 读取并断言、继续 SDIO 初始化；最后可检查 camera.isExhausted
await cmd.close();
await event.close();
await camera.dispose();
```

测试内的 `_ChannelClient`（`replay_handshake_test.dart`）演示了在 `Transport` 上做最小分帧读取的写法；M1 的 `PtpIpCodec` 会取代它。

## 5. 局限与后续

- **全局顺序假设**：当前按 fixture 全局 `seq` 匹配跨通道 `c2s`。真实抓包里事件通道 `ProbeRequest` 可能落在任意命令中间；若实测 fixture 出现与回放客户端不同的交错，需要把匹配放宽为「按通道各自队列 + 事件按全局时序注入」（新增决策，不改 fixture 格式）。
- **不做响应改写**：响应的 `tid`/字节完全按 fixture 原样发出；客户端应使用与录制一致的 tid 序列（M1 事务层从 1 递增即可满足）。
- **不模拟超时/丢包**：重试、超时路径在 M1 用单独的单测或变体 fixture 覆盖。
- **真机传输**：`SocketTransport`（`dart:io`）在 M1/M2 实现，与 `ReplayTransport` 共用 `Transport` 接口。

## 6. 测试覆盖（`packages/protocol_replay/test/`）

| 文件 | 覆盖 |
|---|---|
| `fixture_test.dart` | 合成 fixture 头/包/序号解析、线字节复原；未知字段与 `trunc` 容忍；各类非法 fixture 拒绝 |
| `replay_handshake_test.dart` | 完整握手回放（33 包：Init 双连接、Probe、SDIO_OpenSession/Connect×3、GetExtDeviceInfo、GetDeviceInfo 分段重组含 `ILCE-7C`/`2.02`、GetStorageIDs、`0xC203` 事件时序、GetAllExtDevicePropInfo）；跨 `send` 拆帧；乱序包报错；错误 opCode 报错；截断包报错 |
| `protocol_replay_test.dart` | 包版本与依赖链接冒烟 |
