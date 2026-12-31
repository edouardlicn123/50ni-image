# 09 · 拍照出错的定位与修复（详细开发文档）

> 状态：**计划已执行（2027-01-01，决策 D41）**；代码 + 离线回归 + debug APK 装机完成，真机结论待用户回填 §7。
> 背景：用户反馈「检查一下为何拍照会出错」。本轮先取证（工作区代码、`adb` 只读状态、真机流水、协议事实库与参考项目），再按「先修代码确定性缺陷 → 让诊断在现场可读 → 交用户实机定因」的顺序推进。

## 1. 取证与结论

### 1.1 现场只读取证（2027-01-01 01:58，GIA_AN00 / Android 12）

| 项 | 观测 |
|---|---|
| Wi‑Fi | `cmd wifi status`：已连 `DIRECT-auE1:ILCE-7C`，5GHz / 5180MHz / RSSI -58；`wlan0=192.168.0.7/16` |
| 相机可达性 | `ping -c 2 192.168.122.1` 通（约 20 ms） |
| PTP 连接 | `/proc/net/tcp` 无 `0x3D86 (15740)` 活跃连接（当时屏幕停在 Wi‑Fi 设置页，未进取景） |
| 装机版本 | `dev.fiftyni.image lastUpdateTime=2027-01-01 01:56:36`，即含工作区未提交的「不出片诊断」改动 |
| 业务日志 | `logcat` 全 buffer 无 `[cap]` 行；荣耀 ROM 吞第三方 `I/flutter`（与 `PROGRESS.md` §7 D37/连接流水一致） |
| UI 文案 | `live_view_page.dart:324` 的 `capture-message` 限 `maxLines: 3`，长诊断尾部「（相机状态：…）」被截断 |

> 因此**不能凭现场日志断言这次具体是哪一个原因**；本轮修的是「会让错误发生或被误报的代码缺陷」，并把诊断做成现场可读，最终定因仍由用户真机回填（§7）。

### 1.2 两层成因

**第一层 · 相机侧（真机已证的事实）**

- `SDIO_ControlDevice(0xD2C1 S1 / 0xD2C2 S2)` 返回 `0x2001 OK` 仅表示机身解析了命令，**不代表快门动作**；出片判断必须看 `0xD215 ShootingFileInfo` bit15 或 `0xD249` 剩余张数（`PROGRESS.md` §7 D31；协议事实库 `docs/06-controls-and-shooting.md` §4.3 / §5）。
- 机身拒绝执行的候选状态：`0xD295=1`（「正在从连接的设备导入影像」，禁用快门）、`0xD264` 遥控限制、`0xD21A` 机身禁用、`0xD21D` 录像中、`0xD213` 未合焦；系统约 2 分钟回收无互联网相机热点后，取景画面是缓存、事务逐个 5s 超时（`PROGRESS.md` §7 2026-12-30 连接流水）。
- `0x920C FreeObjectHandle` 漏发假设已被真机证伪，但仍是协议收尾步骤（`docs/06` §4.3 第 5 条、§3 备注）。

**第二层 · 代码缺陷（工作区现状）**

| # | 文件 / 位置 | 缺陷 | 后果 |
|---|---|---|---|
| C1 | `app/lib/data/live_view_controller.dart:233 pause()`、`:334 _startKeepAlive()`、`:392 _onEvent()` | `runWithPollingPaused` 只停帧轮询；3.5s 保活和 `0xC203` 事件触发的 `0x9209` 全量刷新照样发到同一串行命令通道 | 与快门控制/出片确认抢队列，可把整条链路顶过 30s `captureTimeout` → 误报「拍摄超时」 |
| C2 | `packages/protocol/lib/src/capture/shooting_controller.dart:357` | `onShutterReleased` 在 S1/S2 释放后、**出片确认前**触发，App 立刻显示「已拍摄 · 正在取预览…」 | 先报成功再翻成「拍照失败」，假成功 |
| C3 | `shooting_controller.dart:653 _confirmShot` | 只用 `refreshProperties(changesOnly: true)` 读 `0xD249`，未同时看 `0xD215` ready；属性变更未推送时会误判「未出片」 | 触发 `RequestOneShooting(0xD2C7)` 备选（A7C 语义「待实测」），可能重复拍摄或误报 |
| C4 | `app/lib/data/live_view_controller.dart:100 socketSessionOpener` | 默认 `SessionMode.remoteControl`（`SDIO_OpenSession(1,0)`），只在抛 `SessionException` 时回退 `ptp`；A7C 2.03 golden 实测首条是 `OpenSession(1)` | 若 `SDIO_OpenSession(1,0)` 返回 OK 但 LiveView/快门状态不对，则不会回退，且偏离真机已证路径 |
| C5 | `app/lib/data/capture_controller.dart` 错误文案、`live_view_page.dart:324` | 状态数值拼在建议之后且 UI 限 3 行；`[cap]` 诊断只走 `debugPrint`，现场被 ROM 吞 | 用户与 AI 都拿不到定位所需的状态值 |

## 2. 参考项目经验检索留痕（§5 步骤 2）

| 来源 | 命中事实 | 核实状态 | 可借鉴 / 不可借鉴 |
|---|---|---|---|
| 协议事实库 `G:\git\sony-camera-protocol\docs\06-controls-and-shooting.md` §4.3、§5；`docs\02-handshake-and-session.md` §4.1 | 「不出片」5 项协议侧检查项（内容传送模式、`0xD215` bit15、迟到 tid、取景轮询争用、0x920C 非根因）；A7C 2.03 实测初始化为 `OpenSession(1)` | A（本机 2.03 真机）+ B/C | **可借鉴**：检查清单与会话基线；`RequestOneShooting` 发送值仍标「待实测」 |
| `G:\git\imedecode\docs\PTP_IP_PROTOCOL.md:307,331`（只读规格） | PostView 由 `0xD215` bit15 事件驱动 → `GetObjectInfo(0xFFFFC001)` → `GetPartialObject` → `FreeObjectHandle` | B（规格）/ 官方请求级事实 | **可借鉴**：把 `0xD215` 纳入出片确认，不直接抄源码 |
| `G:\git\SonyCompanion\core\ptp\...\SonyRemoteSession.kt:84,284-295,374-397`（GPL-3.0，只读） | 取景与控制命令共用「one dedicated thread to prevent PTP transaction collisions」；S1 合焦门控与异常路径总释放 S1 | C（第三方，非 A7C） | **只借工程思路**（命令通道排他），不拷代码/注释 |
| `G:\git\a7c-lut-studio`、`G:\git\a7c_custom_lut`、`G:\git\imedecode\docs\CODE_DESIGN.md` | 无 A7C 侧「确认出片」的新事实；`CODE_DESIGN.md:449` 与规格一致（0xD215 bit15 → PostviewDownloader） | — | 未命中新经验 |

完整留痕同步追加到 `design/03-external-reference-notes.md`。

## 3. 目标行为（验收口径）

1. 拍摄期间命令通道独占：帧轮询、3.5s 保活、事件驱动属性刷新全部让路，结束后补一次刷新。
2. 出片确认以相机侧证据为准：`0xD249` 剩余张数下降 **或** `0xD215` bit15 就绪 **或** 新 PostView 对象出现；三者任一命中才算「已拍摄」。
3. 未确认出片时**先不报「已拍摄」**，显示「正在确认出片…」；仅当确认失败且状态诊断明确后才报「拍照失败：<原因>」。
4. `RequestOneShooting(0xD2C7)` 仅在相机状态正常（无内容传送/录像/禁用/限制）且 `0xD215` 与 `0xD249` 均未变化时触发一次，避免重复拍摄。
5. 会话模式回到 A7C 实测的 `OpenSession(1)`（`SessionMode.ptp`），可由注入参数显式选 `remoteControl` 做对照实验。
6. 现场可读的诊断：错误文案把关键状态数值前置；`[cap]` 日志同时写入 LiveViewController 内存日志并暴露可复制文本，绕开 ROM 吞日志。

## 4. 详细改动清单（按步骤）

### 4.1 步骤 1 · 命令通道排他（C1）

`app/lib/data/live_view_controller.dart`：

- 新增 `bool _exclusive = false`（或 `_paused`）：`pause()` 置 true 并停帧轮询；`resume()` 置 false、清 `_refreshAgain` 后补一次 `_runRefresh()`、重启轮询。
- `_keepAliveTick()` 开头 `if (_exclusive) return;`（定时器可保留，但到期空转不发包）。
- `_onEvent()` 在 `_exclusive == true` 时只置 `_refreshAgain = true`，不 `microtask(_runRefresh)`。
- `runWithPollingPaused()` 保持现有 `await pause() / try / finally await resume()` 语义；补 `app/test/live_view_test.dart` 用例：暂停期间 keep-alive tick 与事件刷新均不发事务，resume 后补一次。

### 4.2 步骤 2 · 出片确认与反馈顺序（C2、C3）

`packages/protocol/lib/src/capture/shooting_controller.dart`：

- 把 `onShutterReleased?.call()` 移到 `_confirmShot` 之后？**不改回调时机语义**：新增 `onShotConfirmed`（或在 `onShutterReleased` 时由 `CaptureController` 显示中性文案「快门已发出 · 正在确认出片…」），确认成功后再改为「已拍摄」并触发原 `onShutterReleased` 对应文案。为保持 `design/07` 的两阶段反馈与既有测试，采用：
  - `onShutterReleased` 保留在快门释放后触发，但 `CaptureController._onShutterReleased` 改文案为 `'快门已发出 · 正在确认出片…'`，不置 `captureFailed`；
  - `ShootingController` 新增 `onShotConfirmed` 回调，在 `_confirmShot` 命中或 PostView 到手时触发，`CaptureController` 此时才写 `'已拍摄 · 正在取预览…'`（或 `'已拍摄 · 预览 N KB'`）。
- `_confirmShot`：首探用 `changesOnly: false`（完整 3626 B 表，确保 `0xD249` 与 `0xD215` 都在），后续探测用 `changesOnly: true`；同时读 `ShootingFileInfo.fromProperties(session.properties).isReady` 与 `0xD249 < baseline`，任一成立即 `shot: true`。
- `_retryOneShooting` 的前置条件：诊断无阻塞项（内容传送/录像/禁用/遥控限制/可拍张数为 0）且 `0xD215` 非 ready；触发后同样按「`0xD249` 下降或 `0xD215` ready」确认。
- 补 `packages/protocol/test/capture_test.dart` 用例：`0xD215` ready 但 `0xD249` 未变 → 判出片；`0xD249` 未变且 `0xD215=0` 且机身有阻塞项 → 不发 `RequestOneShooting`。

### 4.3 步骤 3 · 会话基线（C4）

`app/lib/data/live_view_controller.dart`：

- `socketSessionOpener(..., {SessionMode mode = SessionMode.ptp})`：默认 `ptp`，与 A7C 2.03 golden fixture 一致；`remoteControl` 仅作为显式实验开关保留，失败回退逻辑不变。
- 对应 `app/test/live_view_test.dart` 断言默认模式为 `SessionMode.ptp`。

### 4.4 步骤 4 · 现场可观测性（C5）

`app/lib/data/capture_controller.dart`：

- 错误文案改为 `'拍照失败：${diagnosis.label}（${diagnosis.details}）${_noShotAdvice(diagnosis.reason)}'`，状态数值前置。
- 收集 `ShootingController.onLog` 行到环形缓冲（最多 40 行），通过 `CaptureController.captureLogs` 暴露；`LiveViewController.addLog` 同步接收 `[cap]` 行（已有 `_logs` 内存列表），取景页在**拍照失败时**把最后一行 `[cap]` 诊断直接显示在错误文案下方（屏幕可见、便于截图回报），不做长按复制或新弹窗。
- 更新 `app/test/capture_controller_test.dart` 文案与日志断言。

### 4.5 步骤 5 · 文档、回归与真机验收

- 按 `AGENTS.md` §5 步骤 2 把检索结论追加到 `design/03`。
- 离线回归：`packages/protocol` `dart analyze` + `dart test`、`app`/`camera_platform` `flutter analyze` + `flutter test`。
- `flutter build apk --debug` → `adb install -r` 装机（**不声称真机通过**）。
- `PROGRESS.md` §4 追加 D41、§7 追加本任务流水（结论 + 证据 + 下一步）。
- 真机清单交用户（§7）。

## 5. 风险与红线

- **clean-room**：只依据协议事实库、只读规格与参考项目思路，不复制 GPL-3.0 源码/注释，不引入反编译产物。
- **真机由人操作**：AI 只做离线验证与装机，不声称实机拍照成功；所有真机结论由用户回填。
- **不扩大范围**：不改 `camera_platform` Kotlin、不改连接/FAQ/设置、不改协议包依赖（`packages/protocol` 仍零第三方依赖）。
- **可逆性**：会话模式默认改回 `ptp` 与排他暂停均可单独回退；若 D41 真机证实 `remoteControl` 更优，再改默认值并记新决策。

## 6. 离线验证矩阵

| 包 | 命令 | 期望 |
|---|---|---|
| `packages/protocol` | `dart analyze && dart test` | 零问题；新增 `0xD215`/阻塞项用例全绿 |
| `app` | `flutter analyze && flutter test` | 零问题；新增排他暂停、三阶段反馈、状态前置文案用例全绿 |
| `camera_platform` | `flutter analyze && flutter test` | 本轮未触及，保持全绿 |
| APK | `flutter build apk --debug` + `adb install -r` | 构建与装机成功、启动无崩溃（仅编译/启动层面） |

## 7. 待用户真机验收清单（结论由用户回填）

1. 手机连相机热点 → 进入取景 → 点一次快门，记录底部提示文案的**完整内容**（红色报错请逐字给出）。
2. 按快门时相机 LCD 是否显示「正在从连接的设备导入影像」？相机有无快门声？回放里有无新照片？
3. 若有新照片但 App 报「未取到预览」，记下 `0xD249`（可拍张数）与 `0xD215` 的值。
4. 取景页是否出现「快门已发出 · 正在确认出片…」→「已拍摄」的过渡，而不是先报「已拍摄」再翻红。
5. 连续拍两张，确认第二张仍能出片；若失败，记录相机屏幕与 App 文案。
