# 协议规格（docs/spec）

面向贡献者与实现者的**协议事实**文档：只描述索尼相机在 Wi-Fi 上使用的 PTP/IP（ISO 15740）与 Sony SDIO 扩展，供互操作实现参考。

## 依据与边界

- **公开规范**：ISO 15740（PTP）、USB Still Image Capture / MTP 公开规范、UPnP 设备描述惯例。
- **公开可观察事实**：Sony 相机（ILCE-7C，参考机固件 2.02）第三方公开 Wi-Fi 抓包（编号 `reference-2026-11`，不在本仓库）；官方 App 的协议行为观察。
- **clean-room**：本目录只保留协议事实（码值、数据结构、时序、错误语义），**不包含**任何 Sony 专有软件、证书、反编译代码、内部类名或源码位置。细节与推断的核对状态见 `devdocs/PROGRESS.md`。
- 标注「**待实测**」的条目来自间接分析，须以本项目实机抓包复核（见 `docs/A7C_CAPABILITY.md` §5、`devdocs/PROGRESS.md` B2/B3）。

## 约定

- 未特别注明时，所有整数字段均为**小端序（LE）**。
- `u8 / u16 / u32 / u64` 为无符号整数；`s16` 为有符号 16 位。
- 包长度字段一律**包含 8 字节包头**；字节偏移以包起始为 `+0`。
- 十六进制写作 `0x9201`；位范围写作 `bits0..14`、`bit15`。
- 多字节字符串为 UTF-16LE；`PTPString` 为 `u8 字符数 n + 2n 字节 UTF-16LE`（见 [01](01-framing-and-connection.md) §6）。
- 文中的 `A7C` 指 ILCE-7C；`C→H`（client → host，手机/客户端到相机）、`H→C` 为相机到客户端。

## 文档索引

| 文档 | 内容 |
|---|---|
| [01-framing-and-connection.md](01-framing-and-connection.md) | 协议总览、发现（SSDP/HTTP 64321）、双 TCP 连接、8 字节包头、14 种包类型、通用编码约定 |
| [02-handshake-and-initialization.md](02-handshake-and-initialization.md) | 连接握手、Probe 保活、GUID 配对、会话初始化状态机、失败与重试 |
| [03-transactions-and-events.md](03-transactions-and-events.md) | 事务模型（事务号、三阶段、超时）、响应码表、事件通道接收 |
| [04-operations.md](04-operations.md) | 标准 PTP 操作码、SDIO 扩展操作码、对象属性操作、特殊对象句柄 |
| [05-device-properties.md](05-device-properties.md) | 设备属性数据集二进制格式、读写流程、数据类型/格式枚举、关键属性码 |
| [06-events-and-controls.md](06-events-and-controls.md) | 事件码语义、`SDIO_ControlDevice` 载荷规则、31 个控制码与取值 |
| [07-liveview-and-media.md](07-liveview-and-media.md) | LiveView 两条路径（HTTP 流 / PTP 单帧）、PostView、卡内浏览与下载、设置文件与辅助流、标准数据集结构 |

## 相关文档

- 能力边界与 A7C 实测事实：[../A7C_CAPABILITY.md](../A7C_CAPABILITY.md)
- 路线与立项背景：[../OPEN_SOURCE_APP_PLAN.md](../OPEN_SOURCE_APP_PLAN.md)
- 回放 fixture 与抓包工具：`devdocs/design/01-fixture-format.md`、`tools/README.md`
