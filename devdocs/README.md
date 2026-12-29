# devdocs —— 开发内部文档

开发过程文档：计划、进度、设计取舍、调研记录。面向**实现者与 AI 协作者**，不必对最终用户友好，但同样遵守 clean-room 红线（见根目录 `AGENTS.md`）。

## 索引

| 文件 | 内容 | 维护节奏 |
|---|---|---|
| [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md) | V1 实施计划：范围、架构、核心抽象、并发模型、M0–M7 里程碑与验收、测试、风险、排期 | 计划性变更时改；变更须在 `PROGRESS.md` 流水记一条 |
| [PROGRESS.md](PROGRESS.md) | **进度唯一真相源**：里程碑状态、当前焦点、阻塞/待用户、决策记录、量化指标、进度流水 | 每次任务完成或状态变化后立即更新 |
| [design/00-ui-stack-decision.md](design/00-ui-stack-decision.md) | 架构决策：UI 栈与协议层语言（A/B/C → 方案 B：Flutter UI + 纯 Dart 协议层）及不可协商约束 | 决策已拍板；变更须新开决策记录 |
| [design/01-fixture-format.md](design/01-fixture-format.md) | 回放 fixture 的 JSONL v1 格式（头记录/包记录/字段表/截断）与脱敏占位约定（D13） | 格式破坏性变更须升 `version` 并记决策 |
| [design/02-replay-engine.md](design/02-replay-engine.md) | 回放引擎（`protocol_replay`）语义、`Transport` 接口、匹配规则、截断策略与用法（D14） | 回放语义变更须记决策 |
| [design/03-external-reference-notes.md](design/03-external-reference-notes.md) | 外部参考项目（SonyCompanion / a7c_custom_lut / a7c-lut-studio / sevensee）协议事实的来源、核实状态与影响 | 新增/核实协议知识时追加条目 |
| [design/04-reference-code-map.md](design/04-reference-code-map.md) | 浅克隆参考项目代码地图：目录、关键文件、协议常量行号、工程模式与核对发现的矛盾 | 新增参考项目或复核源码时更新 |
| [capture-manual.md](capture-manual.md) | 抓包与实机验证操作手册（B6）：组网、三段抓包、脱敏转 fixture、4 项实机验证记录与回填 | 流程或工具变化时改 |
| [HANDOFF.md](HANDOFF.md) | 交接文档：当前现场、真机实验记录、下一步建议、环境命令、红线 | 每次交接/会话收尾时重写 |
| `design/` | 按里程碑沉淀的设计笔记（接口草案、状态机细节、实测记录） | 按需新建 |

## 规则

- **进度只写在 `PROGRESS.md`**，不要散落在别处；本计划文档不写「已完成 xx%」。
- 里程碑状态取值：`未开始 / 进行中 / 阻塞 / 待验收 / 完成`；改状态必须写明依据（提交、tag、实测结果）。
- 每条进度流水只记结论与证据，不粘贴大段日志。
