# docs —— 对外文档

面向贡献者与使用者的文档。**可以公开、可以进文档站**；不写 IEM 内部类名、反编译细节或任何第三方私有实现痕迹。

## 索引

| 文件 | 内容 | 状态 |
|---|---|---|
| [OPEN_SOURCE_APP_PLAN.md](OPEN_SOURCE_APP_PLAN.md) | 立项准备清单：四条路线对比与选择、开工前准备项、6 项拍板记录 | 已定稿（2026-12-28） |
| [A7C_CAPABILITY.md](A7C_CAPABILITY.md) | A7C 能力边界：实测协议事实、三种会话模式互斥、能/不能做什么、M0 四项实机验证 | 已定稿（2026-12-29）；§5 第 5/6 项待真机确认（第 7 项已部分回填） |
| [REFERENCE_PROJECTS.md](REFERENCE_PROJECTS.md) | 参考项目评估：SonyCompanion、a7c_custom_lut、a7c-lut-studio、sevensee 的内容、可借鉴点、许可与红线、待核实清单 | 调研记录 v2（2026-12-29，补真机 LiveView/5GHz 回填） |
| [spec/README.md](spec/README.md) | 协议规格索引：依据与边界、约定、术语 | 草案 v1（2026-12-29） |
| [spec/01-framing-and-connection.md](spec/01-framing-and-connection.md) | 分包、发现（SSDP/HTTP 64321）、双 TCP 连接、14 种包类型、编码约定 | 草案 v1 |
| [spec/02-handshake-and-initialization.md](spec/02-handshake-and-initialization.md) | 握手、Probe 保活、GUID 配对、会话初始化与重试 | 草案 v1 |
| [spec/03-transactions-and-events.md](spec/03-transactions-and-events.md) | 事务模型、超时、响应码表、事件接收 | 草案 v1 |
| [spec/04-operations.md](spec/04-operations.md) | 标准 PTP / SDIO 操作码、对象属性操作、特殊对象句柄 | 草案 v1 |
| [spec/05-device-properties.md](spec/05-device-properties.md) | 设备属性数据集格式、读写流程、类型枚举、关键属性码 | 草案 v1 |
| [spec/06-events-and-controls.md](spec/06-events-and-controls.md) | 事件码、`SDIO_ControlDevice` 载荷规则、31 个控制码与取值 | 草案 v1 |
| [spec/07-liveview-and-media.md](spec/07-liveview-and-media.md) | LiveView 两条路径、PostView、卡内浏览与下载、设置文件、辅助接口与数据集 | 草案 v1 |

## 放置规则

- 新文档放这里前先问：**它是否只依赖「协议事实 + 本项目决策」？** 是 → `docs/`；涉及内部实现取舍或未定稿工作 → `devdocs/`。
- 协议规格统一进 `docs/spec/`，每篇开头写明依据来源（公开资料 / 实机抓包编号）。
- 新增/改名文件时同步更新本索引与根 `README.md`。
