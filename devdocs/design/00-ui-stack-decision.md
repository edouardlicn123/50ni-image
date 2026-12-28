# 00 · UI 栈与协议层语言决策（A / B / C → 选 B）

> **状态**：已拍板（D11，2026-12-28）
> **影响**：替代 D3 中「协议层做成纯 JVM 模块」的约定；技术选型、模块结构、测试命令同步更新至 `IMPLEMENTATION_PLAN.md`。
> **关联**：`../../../phonekit`（共享 UI 基础库，现位于 `/media/edo/data/git/phonekit`）。

## 1. 背景

立项时（D3）技术栈定为 Kotlin 2.x + Jetpack Compose，协议层是纯 JVM 模块。开工前确认了一点：已有成熟的 Flutter 共享库 `phonekit`（主题、通用组件、i18n、权限等，来自 ProjetCam / ProjetLog）和 Flutter 工程经验；同时本机 Flutter 3.27 / Dart 3.6 工具链可用（见 §5）。

当时 50ni-image 还是 0 行代码，正是定架构的窗口期，因此比较三条路线：

| 方案 | 形态 |
|---|---|
| **A** | Flutter UI + Kotlin/JVM 协议核心，`MethodChannel`/`EventChannel` 桥接 |
| **B** | Flutter UI + **纯 Dart 协议包**，`camera_platform` 薄 Kotlin 插件只做系统胶水 |
| **C** | Kotlin + Jetpack Compose 全原生（原计划） |

## 2. 对比（按长远发展评估）

| 维度 | A：Flutter + Kotlin 协议 | B：纯 Dart 协议 + Flutter | C：Kotlin + Compose |
|---|---|---|---|
| 语言 / 维护面 | 两种语言 + 桥接，模型需双向映射 | **单语言全栈**，模型/事件只定义一次 | 单语言，全原生 |
| 复用 phonekit / 现有积累 | ✅ | ✅ | ❌ 基本重来 |
| 协议核心可移植性 | JVM（Android + 桌面 JVM） | **纯 Dart 包**（Android/iOS/桌面/CLI 均可） | JVM / KMP |
| Android 难点（网络绑定、MulticastLock、前台服务、MediaStore） | 原生侧天然支持 | 一个小型 Kotlin 插件承载，界线清晰 | 原生侧天然支持 |
| 后台下载 / 前台服务 | 原生 Service 持有会话，最稳 | 前台 Service 跑 Dart isolate，略复杂；断点续传兜底 | 最稳 |
| 未来 CrSDK / 多机型 | 原生 Java SDK 同进程最顺 | 作为独立 `CameraBackend` 实现接入 | 顺 |
| 测试 / 回放 | JUnit + fixture | `dart test` + 同款 JSONL fixture | JUnit + fixture |
| 贡献者门槛 | Flutter + Kotlin 都要会 | Flutter 开发者可直接贡献 | Android 原生圈 |
| 性能（物理带宽 ≈1 MB/s） | 足够 | 足够 | 最好 |

## 3. 结论：选 B

理由：

1. **协议核心的价值在「协议事实 + 回放 fixture + 状态机」，不在语言。** 纯 Dart 包（不依赖 Flutter、零第三方依赖、仅用 Dart SDK）同样可离线单测、可回放；且比 JVM 更可移植（Flutter 桌面 / CLI / iOS 都能复用）。
2. **单语言全栈的长期维护成本最低。** 属性、事件、错误码只定义一次，调试堆栈统一；不需要维护两套模型与桥接版本偏移。
3. **Android 系统难点本来就离不开原生**，无论 A/B/C 都要写 Kotlin。B 把这些收进一个薄的本地 Flutter 插件 `camera_platform`，只做系统胶水，不承载协议逻辑，边界稳定。
4. **平滑演进到多后端。** 定义稳定的 `CameraBackend` 接口：未来 `CrSdkBackend`（插件/FFI）、`UsbPtpBackend` 都可替换 `PtpIpBackend`，UI 不动。
5. **风险可控。** 后台下载用前台 Service + 小块分片 + offset 持久化（断点续传）；LiveView 10fps 经 Dart `Stream` 投递，带宽远低于上限。

**不选 A 的原因**：桥接层是为「保留 JVM 协议库」付出的长期双语言成本；本项目的协议库没有 JVM 侧消费刚需，收益不值。
**不选 C 的原因**：放弃 phonekit 与现有 Flutter 积累，从零进入 Kotlin/Compose 栈。

## 4. 架构约束（不可协商）

1. `packages/protocol`：纯 Dart，**零第三方依赖**，不引用 Flutter / 平台代码（可用 `dart:io` 做 `SocketTransport`）。
2. `packages/protocol_replay`、`packages/device`：同为纯 Dart。
3. `camera_platform`（本地 Flutter 插件，Kotlin）：**只做**系统能力——网络绑定（`requestNetwork` + `bindProcessToNetwork` + `NetworkCallback`）、`MulticastLock`、前台 Service（`dataSync`）、`MediaStore`、权限、USB MTP；**不写协议逻辑**。
4. UI 只依赖 `CameraRepository` / 状态流与 `CameraBackend` 抽象，不直接接触 socket 与平台 API。
5. 依赖方向：`app → camera_platform（系统能力）`、`app → device → protocol`；`protocol_replay` 仅在测试中依赖；`protocol` 不反向依赖任何模块。
6. UI 基座复用 `/media/edo/data/git/phonekit`（path 依赖）：主题、通用 widgets、l10n 引擎、权限基座；其 watermark / docx / xlsx / gps 等 Projet 业务模块不使用。
7. 测试离线可跑：`dart test`（纯 Dart 包）+ `flutter test`（app）；fixture 用语言中立的 JSONL。

## 5. 环境核实（2026-12-28）

| 组件 | 位置 | 说明 |
|---|---|---|
| Flutter 3.27.0 / Dart 3.6.0 | `~/flutter` | `~/flutter/bin` 不在默认 PATH |
| JDK 17 | `~/opt/jdk-17` | 含 `javac`，不在默认 PATH |
| Android SDK | `~/android-sdk` | platforms 34/35，build-tools 33/34 |
| Gradle 8.9 | `~/.gradle/wrapper/dists` | 已缓存 |
| phonekit | `/media/edo/data/git/phonekit` | Flutter package，v0.1.0 |

> 原 `AGENTS.md` §8 称「本机无 JDK / Android SDK / Flutter」不准确：它们都在，只是未配置环境变量。

## 6. 目标仓库形态

```
50ni-image/
├── AGENTS.md
├── README.md
├── docs/                          对外文档（决策、能力、脱敏协议规格 spec/）
├── devdocs/                       内部文档（计划、进度、design/）
├── packages/
│   ├── protocol/                  纯 Dart：packet / transaction / sdio / event / session / model
│   ├── protocol_replay/           纯 Dart：JSONL fixture 假相机
│   └── device/                    纯 Dart：DeviceProfile(A7cProfile) + 能力探测模型
├── camera_platform/               本地 Flutter 插件（Kotlin）：系统胶水
├── app/                           Flutter App：data / features / theme
├── tools/                         pcap2fixture.py、redact.py
└── captures/                      原始抓包（gitignore）
```

## 7. 待跟进

- `app` 的 `applicationId` 定稿待确认（B5）；骨架暂用 `dev.fiftyni.image`（`dev.50ni.image` 非法：Android `applicationId` 每段须以字母开头，见 D12）。
- `phonekit` 移动后工作区有大量文件 mode 变更（100644 → 100755）与少量内容改动，接入前先整理并确认版本。
- 若 `phonekit` 全量依赖（geolocator / sensors_plus / image / archive）给包体带来负担，可后续拆出只含 theme/widgets/l10n 的 `phonekit_ui` 子包。
