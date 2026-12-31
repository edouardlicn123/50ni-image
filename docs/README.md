# docs —— 对外文档

面向贡献者与使用者的文档。**可以公开、可以进文档站**；不写 IEM 内部类名、反编译细节或任何第三方私有实现痕迹。

## 索引

| 文件 | 内容 | 状态 |
|---|---|---|
| [OPEN_SOURCE_APP_PLAN.md](OPEN_SOURCE_APP_PLAN.md) | 立项准备清单：四条路线对比与选择、开工前准备项、6 项拍板记录 | 已定稿（2026-12-28） |
| [A7C_CAPABILITY.md](A7C_CAPABILITY.md) | A7C 能力边界：实测协议事实、三种会话模式互斥、能/不能做什么、M0 四项实机验证 | 已定稿（2026-12-29）；§5 第 5/6 项待真机确认（第 7 项已部分回填） |
| [REFERENCE_PROJECTS.md](REFERENCE_PROJECTS.md) | 参考项目评估：SonyCompanion、a7c_custom_lut、a7c-lut-studio、sevensee 的内容、可借鉴点、许可与红线、待核实清单 | 调研记录 v2（2026-12-29，补真机 LiveView/5GHz 回填） |
| `G:\git\sony-camera-protocol` | **协议事实库（外部同级项目，2026-12-31 迁出）**：原 `spec/` 7 篇规格与 `sony-official/` 官方转写已全部重写整理为 12 篇分类文档 + 完整码表；入口 `INDEX.md`，来源对照 `CODE_MAP.md` | 整理基线（2026-12-31） |

## 放置规则

- 新文档放这里前先问：**它是否只依赖「协议事实 + 本项目决策」？** 是 → `docs/`；涉及内部实现取舍或未定稿工作 → `devdocs/`。
- 协议规格与完整码表统一维护在 `G:\git\sony-camera-protocol`（见 `AGENTS.md` §7.3），本目录不再放协议规格正文；新增文档只放「本项目决策与能力边界」。
- 新增/改名文件时同步更新本索引与根 `README.md`。
