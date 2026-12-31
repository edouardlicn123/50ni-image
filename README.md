# 50ni-image

App for some of the sony camera's photos transfer.

开源 Android 相机客户端：通过 Wi-Fi **PTP/IP（TCP 15740）** 连接 Sony 相机，提供
**实时取景 · 拍照/录像控制 · 参数调整 · 卡内浏览与下载（JPEG / ARW / 视频）**。
V1 唯一目标机型：**ILCE-7C（A7C）**；后续机型靠能力探测与 `DeviceProfile` 扩展。

- 许可证：[Apache-2.0](LICENSE)（见 [NOTICE](NOTICE)，声明与 Sony 无关）
- 状态：**M1 协议核心完成（真机 2.03 验证）**；M2 连接体验已实现（真机验收 1/3）；M3 取景与状态已实现（真机已确认能显示取景画面，帧率/模式跟随/回前台待验）；M4 拍摄与录像已实现（离线全绿，真机待验）；M0 余 B2 ②③④ / B3 抓包等用户配合 → 详见 [devdocs/PROGRESS.md](devdocs/PROGRESS.md)
- 技术栈：Flutter 3.x（Dart 3.6）· 纯 Dart 协议层（零第三方依赖）· `camera_platform` 薄 Kotlin 插件（系统胶水）· UI 基座复用 `phonekit`
- 上游分析参考（只读外部目录，不进本仓库）：`/home/edo/imedecode/`（IEM 7.8.6 逆向分析）
- **协议事实库（2026-12-31 已迁出）**：`G:\git\sony-camera-protocol` —— 12 篇按功能性质分类的协议文档、完整码表、`INDEX.md` 主题速查与 `CODE_MAP.md` 代码地图；本仓库不再保留 `docs/spec/` 与 Sony 官方 PDF 转写，规则见 [AGENTS.md](AGENTS.md) §7.3
- 外部参考项目（只读；SonyCompanion / a7c_custom_lut / a7c-lut-studio 为 GPL-3.0 开源，仅借协议事实/思路；sevensee 仅公开文档）：[docs/REFERENCE_PROJECTS.md](docs/REFERENCE_PROJECTS.md)
- UI 共享库：`/media/edo/data/git/phonekit`（本地 Flutter package）

## 文档

| 位置 | 说明 |
|---|---|
| [AGENTS.md](AGENTS.md) | **协作者 / AI 先读**：硬规则（clean-room）、目录、流程、DoD |
| [devdocs/PROGRESS.md](devdocs/PROGRESS.md) | 进度跟踪（唯一真相源）：里程碑状态、当前焦点、阻塞、决策、流水 |
| [devdocs/IMPLEMENTATION_PLAN.md](devdocs/IMPLEMENTATION_PLAN.md) | V1 实施计划：范围、架构、核心抽象、M0–M7、测试、风险、排期 |
| [devdocs/design/00-ui-stack-decision.md](devdocs/design/00-ui-stack-decision.md) | 架构决策：为何选 Flutter UI + 纯 Dart 协议层（方案 B）与不可协商的约束 |
| [devdocs/design/01-fixture-format.md](devdocs/design/01-fixture-format.md) | 回放 fixture 的 JSONL v1 格式与脱敏占位约定 |
| [devdocs/design/02-replay-engine.md](devdocs/design/02-replay-engine.md) | 回放引擎（`protocol_replay`）语义、`Transport` 接口与匹配规则 |
| [docs/OPEN_SOURCE_APP_PLAN.md](docs/OPEN_SOURCE_APP_PLAN.md) | 立项准备清单：路线选择（PTP/IP vs WebAPI vs CrSDK）、准备项、拍板记录 |
| [docs/A7C_CAPABILITY.md](docs/A7C_CAPABILITY.md) | A7C 单机能力边界：能做什么、三模式互斥、M0 实机验证清单 |
| [docs/REFERENCE_PROJECTS.md](docs/REFERENCE_PROJECTS.md) | 参考项目评估：SonyCompanion / a7c_custom_lut / a7c-lut-studio（GPL-3.0）/ sevensee（仅文档）与可借鉴点、待核实清单 |
| `G:\git\sony-camera-protocol` | **协议事实库（2026-12-31 迁出）**：12 篇分类协议文档 + 完整码表附录；先读其 `INDEX.md`（主题速查直达章节），来源对照见 `CODE_MAP.md`，贡献者名单见其 `README.md` |
| [devdocs/capture-manual.md](devdocs/capture-manual.md) | 抓包与实机验证操作手册（B6）：组网、三段抓包、脱敏转 fixture、4 项验证记录 |
| [docs/README.md](docs/README.md) / [devdocs/README.md](devdocs/README.md) | 两个文档目录的定位与索引 |

## 参考项目与致谢

外部参考项目（只读参考；前三者为 GPL-3.0 开源，只借协议事实与思路、不拷贝代码；sevensee 仓库仅公开文档、无源码/无许可证；评估见 [docs/REFERENCE_PROJECTS.md](docs/REFERENCE_PROJECTS.md)）：

| 参考项目 | 作者 | 项目 README / NOTICE 中致敬或提及的作者 |
|---|---|---|
| [Zephyr73/SonyCompanion](https://github.com/Zephyr73/SonyCompanion) | **Zephyr**（`Zephyr73`） | **Vereș Deni-Alex**（<https://www.veresdenialex.com/>，Sony Film Simulation）；第三方库作者见其 `THIRD_PARTY_NOTICES.md` |
| [edwardvon/a7c_custom_lut](https://github.com/edwardvon/a7c_custom_lut) | **edwardvon** | **dino2048**（[ZV-E10-Custom-LUT](https://github.com/dino2048/ZV-E10-Custom-LUT)）、**751K**（[sony-look-bridge](https://github.com/751K/sony-look-bridge)）、**ma1co**（[Sony-PMCA-RE](https://github.com/ma1co/Sony-PMCA-RE)） |
| [chanhf/a7c-lut-studio](https://github.com/chanhf/a7c-lut-studio)（索创） | **Evan**（`chanhf`） | **edwardvon**（`a7c_custom_lut`、`a7c_lut_studio`）、**kalicyh**（[ImagingEdge-Next](https://github.com/kalicyh/ImagingEdge-Next)，MIT）、**Zephyr73**（`SonyCompanion`）、**nolan2628**（`ZVE10-Plugin`）、**HYPOXIC**（《Sony Camera BLE Control Protocol》）、**王总、郑星星儿、cmsang 与 a7c 交流群开发者们**；其 `NOTICE.md` 另致谢 `chanhf/sony-a7c-playback-focus-2.03`、`chanhf/sony-a7c-dualhud-2.03`、`yyffqq261020-yu/sony-a7c-fw203-adapter`、`zxc8023xiao-cell/a7c-look-focus-dualexp` |
| [ProductivityToys/sevensee](https://github.com/ProductivityToys/sevensee)（SevenSee） | **Productivity Toys**（`ProductivityToys`） | **@SummerMrX（夏天）**（README「Contributors & Acknowledgements」）；该仓库仅公开文档与 Release，无源码、无 `LICENSE` 文件 |

> 以上作者与致谢名单摘自各项目自己的 README / NOTICE；50ni-image 仅作转记与感谢，与这些项目/作者无隶属、合作或背书关系。`chanhf` 的 `zvlook-curves`、`zvc-lut-library` 为索创作者自有项目。

## 仓库结构（现状 → 目标）

```
50ni-image/
├── AGENTS.md         # 协作/AI 工作指引与红线
├── README.md
├── docs/             # 对外文档：决策、能力评估、参考项目评估（协议规格已迁出至 G:\git\sony-camera-protocol）
├── devdocs/          # 开发内部文档：实施计划、进度、设计笔记、抓包手册
├── packages/         # 纯 Dart：protocol（零第三方依赖）/ protocol_replay / device
├── camera_platform/  # 本地 Flutter 插件（Kotlin）：网络绑定、前台 Service、MediaStore、USB MTP
├── app/              # Flutter App：data / features / theme
└── tools/            # 抓包脱敏与 fixture 转换：redact.py、pcap2fixture.py + 自测（见 tools/README.md）
```

## 合规红线（clean-room）

- **不引入**任何反编译产物（`decompiled*`、`smali_patches`、`extracted`、`libpmmtp.so` 等）
- **不使用** Sony 商标、图标、`DeveloperID`、`getTp` 常量、APK 证书或私钥
- 协议实现只依据**协议事实**（数值、时序、字段布局），依据可由公开资料或用户实机抓包复核；细则见 [AGENTS.md](AGENTS.md)
