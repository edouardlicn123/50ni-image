# devdocs —— 开发内部文档

开发过程文档：计划、进度、设计取舍、调研记录。面向**实现者与 AI 协作者**，不必对最终用户友好，但同样遵守 clean-room 红线（见根目录 `AGENTS.md`）。

## 1. 文档编号规则（2026-12-31 起，适用于 `devdocs/` 全部文档）

### 1.1 规则

1. `devdocs/` 目录下**所有** `.md` 文档（含 `design/` 子目录）文件名必须以**两位数字序号**开头，格式 `NN-slug.md`（`NN` 为 `00`–`99`）。
2. 序号在**每个目录内独立**编号，按文档**首次纳入仓库的时间**递增；同一时间纳入的按职责/字母序定序。新增文档取本目录当前最大序号 +1，不回填、不插队。
3. 目录索引 `README.md` 为唯一例外，保留原名（编辑器与托管平台自动识别目录索引）；它不算「文档」。
4. 章节标题同样使用数字层级序号（`## 1.` / `### 1.1`），与 `IMPLEMENTATION_PLAN.md`、`PROGRESS.md` 既有习惯一致。
5. 已带序号的文档不得随意改号；确需调整须在 `PROGRESS.md` §7 记一条并同步全部引用。

### 1.2 现存未带序号文档的补号对照表（按首次纳入时间）

| 拟用序号 | 现行文件名 | 建议文件名 | 首次纳入仓库 |
|---|---|---|---|
| 00 | `PROGRESS.md` | `00-PROGRESS.md` | 2026-12-28 18:18 |
| 01 | `IMPLEMENTATION_PLAN.md` | `01-IMPLEMENTATION_PLAN.md` | 2026-12-28 18:18 |
| 02 | `capture-manual.md` | `02-capture-manual.md` | 2026-12-29 09:06 |
| 03 | `HANDOFF.md` | `03-HANDOFF.md` | 2026-12-29 12:43 |
| — | `README.md` | 保留原名（§1.1 第 3 条例外） | 2026-12-28 18:18 |

`design/` 子目录已有 `00`–`04`，全部符合规则；`design/05` 曾由 `05-reference-protocol-inventory.md` 占用，该文档已于 2026-12-31 重写整理并迁出至 `G:\git\sony-camera-protocol`，序号由 `05-connection-experience-redesign.md` 复用。

> **执行约定**：本次只落规则与对照表，**不执行重命名**（重命名会牵动 `AGENTS.md`、根 `README.md`、`docs/README.md`、`PROGRESS.md`、`HANDOFF.md`、`design/03`、`design/04` 等处引用）。日后整理时按上表执行重命名，并同步全部引用、在 `PROGRESS.md` §7 记一条流水。**从本规则生效之日起，新建文档一律直接带序号**，不得再出现无序号文件名。

## 2. 索引

| 文件 | 内容 | 维护节奏 |
|---|---|---|
| [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md) | V1 实施计划：范围、架构、核心抽象、并发模型、M0–M7 里程碑与验收、测试、风险、排期 | 计划性变更时改；变更须在 `PROGRESS.md` 流水记一条 |
| [PROGRESS.md](PROGRESS.md) | **进度唯一真相源**：里程碑状态、当前焦点、阻塞/待用户、决策记录、量化指标、进度流水 | 每次任务完成或状态变化后立即更新 |
| [design/00-ui-stack-decision.md](design/00-ui-stack-decision.md) | 架构决策：UI 栈与协议层语言（A/B/C → 方案 B：Flutter UI + 纯 Dart 协议层）及不可协商约束 | 决策已拍板；变更须新开决策记录 |
| [design/01-fixture-format.md](design/01-fixture-format.md) | 回放 fixture 的 JSONL v1 格式（头记录/包记录/字段表/截断）与脱敏占位约定（D13） | 格式破坏性变更须升 `version` 并记决策 |
| [design/02-replay-engine.md](design/02-replay-engine.md) | 回放引擎（`protocol_replay`）语义、`Transport` 接口、匹配规则、截断策略与用法（D14） | 回放语义变更须记决策 |
| [design/03-external-reference-notes.md](design/03-external-reference-notes.md) | 外部参考项目（SonyCompanion / a7c_custom_lut / a7c-lut-studio / sevensee）协议事实的来源、核实状态与影响 | 新增/核实协议知识时追加条目 |
| [design/04-reference-code-map.md](design/04-reference-code-map.md) | 浅克隆参考项目代码地图：目录、关键文件、协议常量行号、工程模式与核对发现的矛盾 | 新增参考项目或复核源码时更新 |
| [design/05-connection-experience-redesign.md](design/05-connection-experience-redesign.md) | **详细开发文档**：连接体验 1–4 修复、密码记忆与认证失败分流、重抢收敛、连接界面四轮重设计（折叠状态条 / 底部导航栏 / 圆角矩形上列 / 统一连接长条）、改动清单、测试与真机验收 | **已实施**（2026-12-31，D32）；真机验收结论回填 §9；§6.1 菜单规格按 06 修订、按 D39 再改为底部导航栏 |
| [design/06-faq-and-wifi-stability-guide.md](design/06-faq-and-wifi-stability-guide.md) | 底部导航三项（主页 / 设置 / 常见问题，D36 顺序；D39 由三横线菜单改为底部导航栏）形态规格、FAQ 页默认折叠答案、设置页（忘记密码 + 主题设置）与 phonekit `pickTheme` 溢出绕开说明 + **荣耀自动切 Wi-Fi 解决教程母本**（现象、ROM 选网成因与真机证据、5 步操作、已实测有效/无效/待验证区分、验证步骤、进阶 adb 只读核对）、改动清单与验收 | 新建（2026-12-31）；App 内 FAQ 文案须与 §4 同源，教程步骤待用户实机验证后回填 |
| [design/07-capture-latency-budget.md](design/07-capture-latency-budget.md) | 拍摄时延预算与提速：改动前的分段耗时表（固定 900 ms 半按盲等 / 拍后诊断刷新 / PostView 轮询与分片 / UI 反馈）、`0xD213` 合焦门控依据、两阶段反馈、分段耗时埋点格式与待实测项（D38） | 新建（2027-01-01）；真机分段耗时实测后回填 §6 |
| [design/08-bottom-navigation-shell.md](design/08-bottom-navigation-shell.md) | **App 外壳结构规格**：三横线菜单改底部导航栏（D39）的方案对比与拍板、`HomeShell` 壳（唯一 Scaffold + 标题随栏目 + Material 3 `NavigationBar` 三目的地）、三个栏目降级为栏目内容的原因（snack bar 必须落在可见的壳上）、惰性构建与取景页全屏语义、改动清单与真机验收 | 新建（2027-01-01）；真机 5 条验收（底栏三项 / 原地切栏 / 连接状态不重置 / 取景全屏）待用户回填 |
| [design/09-capture-failure-diagnosis-and-fix.md](design/09-capture-failure-diagnosis-and-fix.md) | **拍照出错的定位与修复**（D41）：现场只读取证、相机侧与代码侧两层成因、参考项目留痕、5 步改动清单（命令通道排他 / `0xD215`+`0xD249` 出片确认与三阶段反馈 / 会话模式回 A7C 基线 / 诊断前置与可复制 / 离线回归与真机清单） | 新建（2027-01-01）；实现与离线回归本轮完成，真机清单待用户回填 §7 |
| [design/10-home-shell-and-connection-indicator.md](design/10-home-shell-and-connection-indicator.md) | **相机连接设置页、50ni 顶栏与连接状态灯**（D42 计划）：底栏 3→4 目的地、原连接页搬家、左上「50ni」+ 红/绿灯状态芯片与点击换 Wi‑Fi 的改动清单、参考项目留痕与真机验收 | 新建（2027-01-01）；**计划待用户拍板 §2 的 2 个选项后执行** |
| [capture-manual.md](capture-manual.md) | 抓包与实机验证操作手册（B6）：组网、三段抓包、脱敏转 fixture、4 项实机验证记录与回填 | 流程或工具变化时改 |
| [HANDOFF.md](HANDOFF.md) | 交接文档：当前现场、真机实验记录、下一步建议、环境命令、红线 | 每次交接/会话收尾时重写 |
| `design/` | 按里程碑沉淀的设计笔记（接口草案、状态机细节、实测记录） | 按需新建 |

## 3. 规则

- **文档编号**：见 §1；新建 `devdocs/` 文档必须带两位数字序号前缀，章节用数字层级序号。
- **协议资料已迁出**：`design/05-reference-protocol-inventory.md` 与 `docs/spec/`、`docs/sony-official/` 于 2026-12-31 全部重写整理到 `G:\git\sony-camera-protocol`；查协议事实、完整码表与来源对照一律去该项目的 `INDEX.md` / `docs/appendix-codes.md` / `CODE_MAP.md`（见 `AGENTS.md` §7.3）。
- **进度只写在 `PROGRESS.md`**，不要散落在别处；本计划文档不写「已完成 xx%」。
- 里程碑状态取值：`未开始 / 进行中 / 阻塞 / 待验收 / 完成`；改状态必须写明依据（提交、tag、实测结果）。
- 每条进度流水只记结论与证据，不粘贴大段日志。
