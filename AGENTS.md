# AGENTS.md —— 50ni-image 协作 / AI 工作指引

本文件约束所有在本仓库工作的协作者（人和 AI agent）。**动手之前先读完本文件与 `devdocs/PROGRESS.md`。**

## 0. 项目速览

- **是什么**：开源 Android 相机客户端（Kotlin + Compose），走 Wi-Fi **PTP/IP（TCP 15740）+ Sony SDIO 扩展**。
- **V1 范围**：仅 **ILCE-7C（A7C）**；连接/配对 → LiveView → 拍照/录像 → 参数读写 → 卡内浏览与下载（JPEG/ARW/视频）。
- **当前状态**：计划完成，**尚未写代码**，下一步 M0（详见 `devdocs/PROGRESS.md`）。
- **许可证**：Apache-2.0（`LICENSE` 待 M0 添加）。

## 1. 先读什么（按顺序，够用即止）

1. `devdocs/PROGRESS.md` —— 现在在哪、下一步做什么、在等谁（**最先看**）
2. `devdocs/IMPLEMENTATION_PLAN.md` —— 范围、架构、里程碑与验收、工程约定
3. 按任务需要：`docs/A7C_CAPABILITY.md`（A7C 能/不能做什么、待验证项）、`docs/OPEN_SOURCE_APP_PLAN.md`（路线与拍板）
4. 协议细节：外部只读目录 `/home/edo/imedecode/` 下 `docs/PTP_IP_PROTOCOL.md`（规格）、`ptpip_enums.json`（枚举数值）

## 2. 硬规则（不可协商）

### 2.1 clean-room 红线
- **禁止**把反编译产物带入本仓库：`/home/edo/imedecode/` 下的 `decompiled/`、`decompiled_badcode/`、`smali_patches/`、`extracted/`、`*.apk`、`libpmmtp.so` 等一律不复制、不改写、不翻译进本仓库（含测试数据、注释、变量名）。
- **禁止**使用 Sony 商标/图标、`DeveloperID`（UUID）、`getTp` 常量、APK 签名证书/私钥、`libpmmtp.so`。
- 协议实现只依据**协议事实**（数值、字段布局、时序），来源限于：外部报告中的规格部分、公开资料、**用户实机抓包**。新增任何协议知识，必须能说出依据（写进 `devdocs/` 并注明来源）。
- 路线 D（新版 Scalar WebAPI 的 `getTp` 鉴权）依赖 IEM 的 APK 证书，**不得**以此为基础做联网功能。

### 2.2 技术边界
- `protocol` 模块**零第三方依赖**（仅 Kotlin stdlib + JDK）；`protocol-replay`、`device` 同为纯 JVM，不引用 Android API。
- 依赖方向 `app → feature → data → device → protocol`；`feature` 之间不互相依赖；`protocol` 不反向依赖。
- 新增第三方依赖须：确有必要、许可证兼容 Apache-2.0、记录在 PR/提交说明里。

### 2.3 真机由人操作
- **AI 不假定能直连真机/相机**：不得声称做过真机验证，不得把「真机通过」写进状态位（最多写「待用户验证」）。
- 自动化测试必须**离线可跑**（单测 + pcap 回放）；需要真机的步骤写成清单交用户执行，结论由用户回填后 AI 再更新文档。
- 相机与抓包相关改动（opcode、属性、时序、分片）先有回放用例，再改实现。

### 2.4 隐私与脱敏
- 不入库：相机序列号、MAC（`X_MacAddress`）、真实 GUID、用户名路径、原始 pcap。
- 原始抓包放 `captures/`（`.gitignore`），仅入库 `tools/redact.py` 处理后的 JSONL fixture。
- 日志不打印 GUID 全量、不打印文件路径。

## 3. 仓库结构

```
AGENTS.md            本文件
README.md            项目门面
docs/                对外文档：决策、能力评估、脱敏协议规格（spec/ 待补）
devdocs/             开发内部文档：IMPLEMENTATION_PLAN.md、PROGRESS.md、design/
protocol/            纯 JVM 协议核心（packet / transaction / sdio / event / session / model）
protocol-replay/     纯 JVM：pcap fixture 当假相机，供单测与离线调试
device/              纯 JVM：DeviceProfile(A7cProfile) + 能力探测模型
data/                Android：CameraRepository、网络绑定、权限、DataStore、MediaStore
feature/             connect / liveview / capture / gallery
app/                 装配、导航、主题、前台 Service、诊断包
tools/               pcap2fixture.py、redact.py 等可复用脚本
```

> 现状只存在 `docs/`、`devdocs/`；其余为 M0 起逐步落地的目标结构。

## 4. 文档职责与更新规则

| 文档 | 放什么 | 不放什么 | 何时改 |
|---|---|---|---|
| `devdocs/PROGRESS.md` | 里程碑状态、当前焦点、阻塞、决策记录、指标、进度流水 | 计划正文、长日志 | **每次任务完成/状态变化/会话收尾** |
| `devdocs/IMPLEMENTATION_PLAN.md` | 范围、架构、抽象、里程碑定义、验收、测试、风险、排期 | 完成百分比 | 计划性变更时（并在 PROGRESS 流水记一条） |
| `docs/*.md` | 公开的决策、能力边界、脱敏规格 | 内部类名、反编译痕迹 | 事实变化时 |
| `devdocs/design/` | 设计笔记、实测记录、选项对比 | —— | 按里程碑新建 |
| `docs/README.md`、`devdocs/README.md` | 目录索引 | —— | 增删文档时同步 |

- 状态取值固定：`未开始 / 进行中 / 阻塞 / 待验收 / 完成`；改「完成」必须有证据（提交、tag、回填链接）。
- `PROGRESS.md` §7 流水 **append-only**：不改写历史条目，更正用新条目说明。

## 5. 工作流程（每个任务的固定节奏）

1. 读 `devdocs/PROGRESS.md`，确认做的是 §2 当前焦点里的任务（或用户新指派）。
2. 若任务改变计划/范围/决策：先改 `IMPLEMENTATION_PLAN.md`（或记入 §4 决策），再动手。
3. 小步实现：先接口/测试向量，再实现，再跑离线测试。
4. **DoD（缺一不算完）**：代码 + 单测/回放用例 + 相关文档更新 +（涉及硬件行为）标注「待用户实机确认」。
5. 更新 `PROGRESS.md`：勾任务、改里程碑完成度/状态、在 §7 末尾追加一条流水（结论 + 证据 + 下一步）。
6. 提交：约定式提交 `feat(scope): ...` / `fix(scope): ...` / `docs(scope): ...`，一个提交只做一件事；分支 `main` 保护，功能短分支；里程碑打 tag（`v0.1.0`=M1 … `v1.0.0`=M7）。

## 6. 工具与脚本约定

- 可复用脚本一律放 `tools/`：必须带 `--help`、参数化输入输出路径、**不写死绝对路径**；被用 ≥2 次就固化成工具。
- Python 3（本机 `python3` 3.13 可用）；工具依赖保持零或最少（标准库优先）。
- 构建/测试命令（M0 建工程后生效）：`./gradlew :protocol:test`、`./gradlew test`；CI 只跑离线测试，**禁止在 CI 里连真机**。

## 7. 外部参考（只读，位于 `/home/edo/imedecode/`，不进本仓库）

> 该目录已与本文档同一套结构：报告在 `docs/`、进度在 `devdocs/PROGRESS.md`、总入口 `PROJECT_INDEX.md`、规则 `AGENTS.md`。下表除 `ptpip_enums.json` 在根目录外，均在 `docs/` 下。

| 文件 | 用途 |
|---|---|
| `docs/PTP_IP_PROTOCOL.md` | 主规格：握手、双连接、33 操作码 / 37 响应码 / 26 事件 / 139 属性 / 31 控制码 / 35 按钮、LiveView、PostView |
| `ptpip_enums.json`（根目录） | 76 枚举 / 1139 项精确数值 |
| `docs/CODE_DESIGN.md` / `docs/CODE_MAP.md` | 参考设计（状态机、线程模型、数据流）——**只借思路，不抄代码/命名** |
| `docs/WEBAPI_TRANSFER_MTP.md`、`docs/LIBPMMTP_TOKEN.md`、`docs/SMALI_PATCH.md` | 仅背景知识（V1 不使用 WebAPI 路线、不使用 `getTp`） |
| `PROJECT_INDEX.md`、`devdocs/PROGRESS.md` | 该分析项目自身的说明与日志（**不要与本仓库 `PROGRESS.md` 混淆**） |

## 8. 环境现状（2026-12-28 核查）

- 本机 PATH 未见 `java` / `gradle` / `javac`，未见 `ANDROID_HOME`；`python3` 3.13 可用。
- `/home/edo/imedecode/tools/jdk-17.0.21.1+2-jre` 只有 JRE（可跑脚本，不能编译 Java/Kotlin）。
- → M0-6 建 Gradle 工程前需先装 JDK 17+ 与 Android SDK（或明确只做纯 JVM 模块先用 JDK）。

## 9. 不要做

- 不要把外部目录的文件整段复制进来，也不要 `git add` 任何 `decompiled*`/`smali*`/`*.apk`/`*.so`/原始 pcap。
- 不要编造实测结果、固件版本、错误码含义；不确定就写「待验证」并列入 `PROGRESS.md` §3。
- 不要同时改多个里程碑的任务（一个提交一个主题）；不要跳过 `PROGRESS.md` 的更新。
