# 05 · 连接体验修复与连接界面重设计（详细开发文档）

| 项 | 值 |
|---|---|
| 文档编号 | `design/05-connection-experience-redesign.md` |
| 状态 | **已实施**（2026-12-31，决策 D32；离线全绿，真机 7 条清单待用户验收） |
| 建立时间 | 2026-12-31 11:42 |
| 依据 | 2026-12-31 真机取证（A 级）、参考项目只读检索（B/C 级）、用户四轮界面决策 |
| 适用范围 | `app/lib/features/connect/`、`app/lib/data/connection_controller.dart`、`app/lib/data/network_bridge.dart`、`app/lib/services/wifi_password_store.dart`、`camera_platform/lib/camera_platform.dart`、`camera_platform/android/.../CameraPlatformPlugin.kt`、`app/lib/l10n/tables.dart`、相关测试 |
| 核实状态图例 | **A** 本机 A7C 2.03 / 荣耀 Android 12 实机 · **B** 只读规格与枚举 · **C** 第三方实测或 SDK 推断 · **D** 官方 PDF |

> 序号说明：`design/05` 曾由 `05-reference-protocol-inventory.md` 占用，该文档已于 2026-12-31 重写整理并迁出至 `G:\git\sony-camera-protocol`；本文件按 `devdocs/README.md` §1 编号规则复用 05 序号。本文只描述设计，不执行任何代码处理。

---

## 1. 背景与目标

### 1.1 用户观察到的现象

1. **探测需要点两次才能连上**：
   - 第一次点 `一键探测相机` 只扫出热点列表并提示「点下方热点名称连接」；
   - 第二次点热点才真正发起连接，还要过系统确认框；
   - busy 期间点击无任何反馈，主观上像「第一次白点了」。
2. **曾经连接过又提示连不上**：
   - 记住的密码不生效，反复弹输密码框；
   - 掉线后短时间内多次弹系统确认框；
   - 界面显示「发现的相机 `192.168.122.1:15740`」但握手失败；
   - 阶段卡在 `preparing`，按钮全灰。
3. **相机 Wi-Fi 自动掉线**（本轮不解决，但影响判定）：
   - 2026-12-31 05:43 长连复测证明是荣耀 WLAN+ 智能选网把无互联网热点降到 `Score(0)` 后主动切回家 Wi-Fi `he`，**相机没关热点**；`leaseDuration=86400` 排除 120 s 租约假设。详见 `G:\git\sony-camera-protocol\docs\09-connection-layer.md` §3.1。

### 1.2 本轮目标

1. 把「一键探测」改成真正的**一键连接**；
2. 修复密码记忆，使密码在重启 App 后仍有效，且**确证密码错时自动要求重输**；
3. 收敛掉线后的重抢风暴，避免确认框反复弹；
4. 清理切网/回前台时的残留状态，消灭假象提示；
5. 按用户四轮决策重设计连接界面（含折叠状态条、右上角菜单、圆角矩形按钮、统一「连接」长条）。

### 1.3 非目标

1. 不改协议层（`packages/protocol`）与拍摄/取景链路；
2. 不改相机侧「常时连接」机制（结论：机身菜单只读状态镜像，App 不能写）；
3. 不引入前台 Service / BLE 唤醒（A7C 无 `CC08`）；
4. 不改 `WifiNetworkSpecifier` 主路径（已证伪 suggestion 静默路径）。

---

## 2. 现状与代码链路

### 2.1 关键文件与符号

| 层 | 文件 | 关键符号 |
|---|---|---|
| UI | `app/lib/features/connect/connect_page.dart` | `ConnectPage`、`_joinAndConnect`、`_connectToWifi`、`_showJoinDialog`、`_JoinWifiDialog`（:520）、`_registerWifiWithSystem` |
| 状态机 | `app/lib/data/connection_controller.dart` | `joinWifi`（:146）、`registerWifiWithSystem`（:180）、`forgetWifiPassword`（:199）、`probeCamera`（:267）、`connect`（:288）、`connectManual`（:310）、`_onNetworkEvent`、`onAppResumed`、`_scheduleReconnect` |
| 桥接 | `app/lib/data/network_bridge.dart` | `requestCameraNetwork`、`openWifiAddNetworks` |
| 密码存储 | `app/lib/services/wifi_password_store.dart` | `WifiPasswordStore`（`read`/`save`/`clear`）、`CameraPlatformWifiPasswordStore` |
| 平台 API | `camera_platform/lib/camera_platform.dart` | `readWifiPassword`（:56）、`saveWifiPassword`（:64）、`clearWifiPassword`（:73）、`openWifiAddNetworks`（:144）、`enum WifiJoinFailure`（:253）、`class CameraNetworkJoinOutcome`（:264） |
| 原生 | `CameraPlatformPlugin.kt` | `requestViaSpecifier`（:243）、`onUnavailable`（:293）、`timeoutRunnable`（:325）、`joinOutcome`（:420）、`startNetworkSentinel`（:469）、`scheduleReacquire`（:551）、`KEY_WIFI_PASSWORD_PREFIX`（:842）、`REACQUIRE_DELAY_MS=1500`（:845）、`MAX_REACQUIRE_ATTEMPTS=5`（:846）、`SENTINEL_INTERVAL_MS=4000`（:847）、`passwordKey`（:851） |
| 发现 | `app/lib/services/camera_discovery.dart` | 700 ms TCP 探测 `192.168.122.1:15740` |
| 文案 | `app/lib/l10n/tables.dart` | `一键探测相机`（:13）、`指定 Wi-Fi`（:22）、`连接 Wi-Fi`（:26）、`在系统设置登记一次`（:43）、`进入取景`（:60） |
| 测试 | `app/test/widget_test.dart` | 11 处文案/key 断言（:21–26、:55–62、:92–100、:129–134、:167–172、:209–219、:253–259） |

### 2.2 当前连接流程

1. `probeCamera()` → `prepare` → `discover` → `scanWifi`；**扫到热点只列出，不自动 join**；开头 `if (isBusy || wifiScanBusy) return` 静默吞点击。
2. 用户点热点 → `_joinAndConnect` → `joinWifi(ssid, password)` → Kotlin `requestViaSpecifier` → 系统确认框 → `onAvailable` 绑定网络。
3. join 成功后**立即**调用 `discover()`（700 ms TCP 探测），热点路由未就绪时扑空。
4. `_onNetworkEvent('available')` / `onAppResumed` 用残留 `selected` 自动重连。
5. 失败路径：`join_failed` → `joinWifi` 内 `passwordStore.clear(ssid)`；`_joinAndConnect` 的 `fromSaved` 分支再 clear 一次。

### 2.3 当前原生重抢

1. `onLost` → `scheduleReacquire()`，固定 `REACQUIRE_DELAY_MS=1500`，最多 5 次；
2. `startNetworkSentinel()` 每 4 s 检查 SSID，不在相机热点时重抢；
3. 每次 `requestNetwork` 都会触发 `NetworkRequestDialogActivity`，无人确认则 20 s 超时；
4. 真机 10:57:00–10:57:38 的 38 s 内出现 **6 次** specifier `REGISTER/RELEASE`（id 2858→2865）。

---

## 3. 根因分析

### 3.1 密码记忆失效（A 级真机证据）

1. `run-as dev.fiftyni.image cat shared_prefs/fifty_ni_image.xml` 实际只有 3 个键：`suggestion_ssid=DIRECT-auE1:ILCE-7C`、`suggestion_password=fUp6t9me`、`initiator_guid`；**没有** `wifi_password:<ssid>` 键。
2. 当前 Kotlin 只认 `KEY_WIFI_PASSWORD_PREFIX="wifi_password:"`；`git log -S suggestion_password` 无结果 → `suggestion_*` 是早期 suggestion 静默路径遗留的**孤儿键**，当前代码永不读取。
3. 叠加三层清除，使新密码也存不住：

| # | 环节 | 现状 | 后果 |
|---|---|---|---|
| 3.1.1 | `joinWifi` | 仅 `ok=true` 时 `save` | 确认框未点/取消/20 s 超时 → 从不保存 |
| 3.1.2 | `joinWifi` | `join_failed` 一律 `clear(ssid)` | 而 `join_failed` 判据只是 `isSsidVisible(ssid)`，与密码错无关 |
| 3.1.3 | `_joinAndConnect` | `fromSaved` 分支 `forgetWifiPassword` | 二次清除 |

### 3.2 需要点两次

1. `probeCamera()` 无自动 join（§2.2 第 1 条）；
2. `isBusy || wifiScanBusy` 静默 return；
3. join 成功后立即 700 ms TCP 探测，路由未就绪扑空 → 不会自动进握手。

### 3.3 曾经连过又连不上

1. 密码被误删（§3.1）；
2. 重抢风暴（§2.3 第 4 条）反复弹确认框；
3. `preparing` 阶段 UI 干等 20 s 原生超时，按钮全灰；
4. 残留 `endpoints` / `selected` 未清空，界面显示旧地址，回前台拿旧地址必做一次失败握手；
5. 每次新连接先注销上一个网络请求，若旧请求正撑着相机热点，注销会让系统立刻拆网切回家 Wi-Fi。

### 3.4 已证伪/已定论（不再重试）

| 结论 | 证据 |
|---|---|
| 数据面 ping / 制造取景流量可保活 | 15–30 Hz `GetObject(0xFFFFC002)` + MulticastLock 仍掉线 |
| DHCP 租约 120 s 导致掉线 | `leaseDuration=86400` |
| `WifiLock` 能挡住系统选网 | 只管射频省电；`lockMode=4` 已生效但 123 s 仍切网 |
| 「静默重抢」可行 | 每次 `requestNetwork` 必弹确认框，无人值守不成立 |
| 写 `0xD296` / 发 `0xD2E8` 可阻止相机关 Wi-Fi | 前者是只读状态镜像，后者是主动关 Wi-Fi |
| `WifiNetworkSuggestion` 静默切换 | 只是候选，系统不会从家 Wi-Fi 切到无互联网热点 |

---

## 4. 需求与累计决策

### 4.1 功能决策

| # | 决策 | 来源 |
|---|---|---|
| 4.1.1 | `join_failed` 分流：区分「用户取消/超时」与「确证密码错」，前者不清密码 | 用户 1–4 授权 |
| 4.1.2 | **确证密码错就自动要求重输**，不能把判断推给用户 | 用户纠正（第一轮方案判窄了） |
| 4.1.3 | 扫到唯一相机热点时自动 join，成功后给链路 1–2 s 就绪再探测 | 1–4 之 2 |
| 4.1.4 | 重抢退避 + 到上限停并通知用户 | 1–4 之 3 |
| 4.1.5 | 切网/回前台清残留 `endpoints`/`selected` | 1–4 之 4 |
| 4.1.6 | 输入即保存；只有确证认证失败才自动 clear；`readWifiPassword` 做旧键迁移 | 密码根因 |
| 4.1.7 | 删除「在系统设置登记一次」整条 UI 调用链 | 用户决策 1 |
| 4.1.8 | 成功不自动跳转取景（默认） | 前轮默认 |

### 4.2 界面决策（四轮累计）

| # | 决策 |
|---|---|
| 4.2.1 | 除「连接」按键维持长条外，`探测` / `打开指定 Wi-Fi` 改为**圆角矩形**；热点列表**一直显示**；从上到下依次为「探测/打开指定 Wi-Fi 和其它按键」→ 现有列表（默认仅疑似相机 Wi-Fi）→ 指定 Wi-Fi（点指定后展开，默认隐藏）→ 连接 |
| 4.2.2 | 右上角三横线按键，把「忘记密码」移入；「进入取景」移到上列；上列图标缩小；取消「系统登记一次」 |
| 4.2.3 | 忘记密码**只要选项、不要提示**：无功能说明、无执行后 SnackBar、无确认弹框 |
| 4.2.4 | **已连接相机状态设计为一个按键，下方内容默认隐藏，点击按键显示**：状态条可点，展开区默认收起，点一下展开 |

### 4.3 「忘记相机密码」的实际语义

1. 链路：菜单项 → `forgetWifiPassword(ssid)` → `passwordStore.clear(ssid)` → Kotlin `clearWifiPassword` → `prefs.edit().remove("wifi_password:" + ssid)`；
2. **只**删 `fifty_ni_image.xml` 里那一条密码；不动 Android `configuredNetworks`、不动 `WifiNetworkSpecifier` 批准记录、不断开当前 Wi-Fi、相机热点不受影响；
3. 唯一用途：相机换过密码/重置后清掉 App 记的旧密码；
4. 与旧键迁移联动：执行时**必须同时清** `wifi_password:<ssid>` 与 `suggestion_ssid` / `suggestion_password`，否则下次启动迁移会把旧密码灌回来。

### 4.4 认证失败信号（B/C 级）

1. Android SDK 34 已核实 `WifiManager.EXTRA_SUPPLICANT_ERROR` / `ERROR_AUTHENTICATING` 可用，`SUPPLICANT_STATE_CHANGED_ACTION` 广播携带认证失败原因；
2. `ConnectivityManager.NetworkCallback.onUnavailable()` **不带原因码**（`javap` 核实为空参数）；
3. 因此分流按「有没有确证信号」，不按用户判断；
4. **C 待实测**：荣耀 Android 12 + `WifiNetworkSpecifier` 路径下三方 App 能否收到该广播（framework `WifiNetworkFactory` 管理，广播可能受限）；Android 13+ 动态注册需 `RECEIVER_NOT_EXPORTED`。收不到则走 §5.5 兜底，行为不变。

---

## 5. 详细设计

### 5.1 原生层（`CameraPlatformPlugin.kt`）

1. **认证失败广播**：动态注册 `SUPPLICANT_STATE_CHANGED_ACTION`，收到 `EXTRA_SUPPLICANT_ERROR == ERROR_AUTHENTICATING` 时置 `authErrorSeen=true` 并记录 SSID；`requestViaSpecifier` 结束/超时时复位。
2. **`joinOutcome` 扩展**：`detail` 增加 `authError=1`（确证认证失败）与 `attempts=N`（同一 SSID 连续失败次数）；`reason` 增加 `auth_failed` 取值。
3. **旧键迁移**：`readWifiPassword` 在新键缺失时，若 `suggestion_ssid == ssid` 则读 `suggestion_password` → 写入 `wifi_password:<ssid>` → 删 `suggestion_ssid`/`suggestion_password`；真机现存 `fUp6t9me` 立即可用。
4. **`clearWifiPassword` 扩展**：新增「连旧键一起清」的入口（供「忘记相机密码」调用），普通失败分流不调用它。
5. **重抢收敛**：`REACQUIRE_DELAY_MS` 从固定 1500 改为 1.5→3→6→12→24 s 退避（上限 30 s）；`MAX_REACQUIRE_ATTEMPTS` 到上限后停止并通过 EventChannel 发 `reacquire_exhausted`；`scheduleReacquire` 与 `startNetworkSentinel` 去重，同一时刻只保留一个活跃请求。
6. **`openWifiAddNetworks` 底层能力保留**但标为未使用（UI 调用链删除）。

### 5.2 平台 API 层（`camera_platform.dart`）

1. `enum WifiJoinFailure` 新增 `authFailed`；
2. `CameraNetworkJoinOutcome` 的 `detail` 透传 `authError` / `attempts`；
3. 新增「连旧键一起清」的方法通道封装；
4. `openWifiAddNetworks` 保留但 UI 不再调用。

### 5.3 Dart 状态机（`connection_controller.dart`）

1. `joinWifi`：去掉所有隐式 `clear`；改为「输入即保存」；失败时按 `reason` 返回结构化结果（含 `authFailed`），不自行清除。
2. `probeCamera()` 改为真一键：`prepare` → `discover`（已有相机直接 `connect`）→ `scanWifi` → **唯一疑似相机热点时自动 join**（读已存密码）→ join 成功后给链路 1–2 s 就绪（或 3×700 ms 轮询）再 `discover` → 唯一 endpoint 自动 `connect`；多热点才列出供选。
3. `_onNetworkEvent('lost')` / `onAppResumed` / `_scheduleReconnect`：切网或回前台时清 `endpoints` 与 `selected`；重连前先校验当前 SSID 是相机热点，否则不握手。
4. 删除 `registerWifiWithSystem` 的 UI 调用链（方法本身可保留标未使用）。
5. `forgetWifiPassword` 改为调用「连旧键一起清」入口。

### 5.4 密码与失败分流（`_JoinWifiDialog` / `wifi_password_store.dart`）

| 情况 | 可得信号 | 处理 |
|---|---|---|
| 确证密码错 | `authError=1`（广播） | **自动 `clear` + 直接弹重输密码框**，无需用户先点「密码不对」 |
| 用户取消 / 20 s 超时 | `timeoutRunnable`、`visible=1`、无认证失败 | **不清密码**，提示去点系统确认框，给「重试」 |
| `onUnavailable` 且热点可见 | 无原因码 | 保留密码，弹框给「重试 / 改密码」；**同一 SSID 连续第 2 次失败自动按密码错处理并弹重输框**（兜底，不把判断推给用户） |
| 连上且 TCP 15740 探通 | `onAvailable` + discover 成功 | 确认密码有效 → 正式持久化 |

`WifiPasswordStore` 接口不变；实现层把「连旧键一起清」暴露为显式动作。

### 5.5 UI 层（`connect_page.dart`）

1. `bool _showDetails = false` 控制折叠；状态卡换成可点按键（左侧状态圆点 + 状态文字，右侧「展开 / 收起」）；**展开区默认隐藏**，`probeOnStart` 自动探测不触发展开，只更新状态条文字。
2. AppBar 右上角 `PopupMenuButton`（三横线图标）：**只一项**「忘记相机密码」，点一下直接执行，无提示、无 SnackBar、无确认弹框，菜单关闭。
3. 删除 `_JoinWifiDialog` 的 `onRegister` / `在系统设置登记一次` 按钮与 `_registerWifiWithSystem`。
4. `isBusy` 时显示进度文案而非静默吞点击。
5. 「进入取景」仅在 `phase == connected` 可用，否则置灰。

### 5.6 文案（`l10n/tables.dart`）

1. 新增：`忘记相机密码`、`展开`、`收起`；
2. 删除/停用：`在系统设置登记一次` 及其说明文案、`连接 Wi-Fi`（若表单不再有独立按钮）；
3. 调整失败提示文案以区分「去点确认框」与「重输密码」。

---

## 6. 界面规格（草图 v3 文字化）

### 6.1 收起态（App 启动默认）

1. **底部导航栏**（App 层壳）：三目的地 **「主页」/「设置」/「常见问题」**（2026-12-31 D36 顺序；2027-01-01 D39 由右上角三横线菜单改为底部导航）。标题栏只随栏目变化（`连接相机` / `设置` / `常见问题`），**右上角不再有三横线**；三个栏目由 `HomeShell` 统一承载，各页不再自带标题栏。「忘记相机密码」在设置页内（§5.5 静默约定不变）；FAQ 的层级感放在 FAQ 栏目内、答案默认折叠；结构规格见 `design/08-bottom-navigation-shell.md` 与 `design/06-faq-and-wifi-stability-guide.md` §3.2。
2. 状态按键条：状态圆点 + 状态文字（随 `phase` 变化，busy 时显示进度文案）+ 右侧「展开」；
3. **其下操作区整体隐藏**。

### 6.2 展开态（点状态条后，从上到下）

| # | 区块 | 规格 |
|---|---|---|
| 6.2.1 | ① 上列 | 3 个**圆角矩形**等宽并排（`Row` + `Expanded`）：`探测相机` / `指定 Wi-Fi` / `进入取景`；图标 18→14、无副标题、内边距收窄、`border-radius` 保持 16 |
| 6.2.2 | ② 热点列表 | **常显**（展开态内不因扫描状态条件渲染），默认只列 `cameraWifiNetworks`；点条目 = **选中**（高亮 +「已选」），不直接连接；底部「显示所有 Wi-Fi」开关 |
| 6.2.3 | ③ 指定 Wi-Fi | **默认隐藏**，点上列「指定 Wi-Fi」才展开；SSID + 密码两个输入框，**无独立连接按钮** |
| 6.2.4 | ④ 连接 | **长条全宽**，最底部，**统一执行键** |

### 6.3 「连接」键状态路由

1. 有选中热点 → 读已存密码（含旧键迁移）连它；确证密码错时弹重输框；
2. 展开并填了指定 Wi-Fi → 连指定 SSID，输入即记住；
3. 什么都没选 → 跑完整流程：`prepare` → `discover` → `scan` → 唯一热点自动连 → 就绪后握手；
4. 成功后 `进入取景` 在上列可用，**不自动跳转**。

### 6.4 与既有约束的兼容

1. 「热点列表一直显示」指展开态内部不条件渲染，不与 §6.1 整区默认隐藏冲突；
2. 手动 IP 连接收进「显示所有 Wi-Fi」旁的折叠项；`探测日志` 仍在页面底部；
3. 上列原「小胶囊行」整行消失。

---

## 7. 改动文件清单

| # | 文件 | 改动 |
|---|---|---|
| 7.1 | `CameraPlatformPlugin.kt` | 认证广播、`detail` 加 `authError`/`attempts`、旧键迁移、双键清除、重抢退避 + `reacquire_exhausted`、哨兵去重 |
| 7.2 | `camera_platform.dart` | `WifiJoinFailure.authFailed`、`detail` 透传、双键清除封装 |
| 7.3 | `network_bridge.dart` | 新事件透传（如需）；`openWifiAddNetworks` 调用移除 |
| 7.4 | `connection_controller.dart` | `joinWifi` 去隐式 clear、输入即保存、`probeCamera` 真一键、残留状态清理、`forgetWifiPassword` 改双键 |
| 7.5 | `wifi_password_store.dart` | 暴露「连旧键一起清」显式动作 |
| 7.6 | `connect_page.dart` | 折叠状态条、上列三圆角矩形、常显列表、隐藏表单、底部长条连接、删除系统登记；**右上角三横线菜单已按 D39 整体移出，改由壳的底部导航栏承担**（见 `design/08`） |
| 7.7 | `l10n/tables.dart` | 增/删文案 |
| 7.8 | `widget_test.dart`、`connection_controller_test.dart`、`camera_platform_test.dart` | 断言与新用例 |

---

## 8. 测试计划

### 8.1 现有断言需改

1. 「joinWifi remembers the password only after a successful join」按「输入即保存」改；
2. `widget_test.dart` 11 处文案/key 断言（:21–26、:55–62、:92–100、:129–134、:167–172、:209–219、:253–259）随 UI 重排同步。

### 8.2 新增用例

| # | 用例 |
|---|---|
| 8.2.1 | 认证失败自动重输（旧密码已清） |
| 8.2.2 | 取消/超时不清密码 |
| 8.2.3 | 旧键迁移（`suggestion_password` → `wifi_password:<ssid>`） |
| 8.2.4 | 忘记密码连旧键一起清、且无提示 |
| 8.2.5 | 唯一热点自动连接 / 连接键状态路由 |
| 8.2.6 | 折叠默认收起 / 点击展开 / 展开后热点列表渲染 / 底栏三目的地且无三横线（D39） |
| 8.2.7 | 切网清残留 `endpoints`/`selected` |

### 8.3 命令基线

1. `flutter analyze`（无问题）；
2. 三包测试：`protocol` 139/139、`app` 52/52、`camera_platform` 11/11（当前基线，改后按实际）；
3. `flutter build apk --debug` 装机；APK dex / `kernel_blob.bin` 符号校验。

---

## 9. 真机验收清单

| # | 场景 | 期望 |
|---|---|---|
| 9.1 | 点「探测」后列表出热点、选一个点「连接」 | 一次成功，无需第二次点击 |
| 9.2 | 故意输错密码 | 自动弹重输框，旧密码已清 |
| 9.3 | 不点系统确认框、等超时 | 密码仍在，提示去点确认框 |
| 9.4 | 重启 App | 密码仍在（旧键迁移后 `fUp6t9me` 可用） |
| 9.5 | 设置页点「忘记相机密码」 | 无提示；下次连接必弹输密码框 |
| 9.6 | 5 分钟内观察 | 确认框不反复弹，无请求风暴 |
| 9.7 | App 启动 | 默认只显示状态按键，点开才看到操作区 |

---

## 10. 风险与待实测

| # | 风险 | 处置 |
|---|---|---|
| 10.1 | `SUPPLICANT_STATE_CHANGED_ACTION` 在荣耀 Android 12 + specifier 路径收不到（**C 待实测**） | 走 §5.4「连续 2 次失败按密码错」兜底，行为不变 |
| 10.2 | 旧键迁移与「忘记密码」竞态 | 忘记操作双键同清，迁移前检查新键是否存在 |
| 10.3 | UI 大改导致 `widget_test.dart` 大面积失败 | 按 §8.1 同步断言，不留跳过用例 |
| 10.4 | 系统选网仍会在约 123 s 切走 | 本轮不解决；`reacquire_exhausted` 只做通知，不做无效重抢 |
| 10.5 | 认证广播动态注册权限 | Android 13+ 用 `RECEIVER_NOT_EXPORTED`；merged manifest 已有对应权限 |

---

## 11. 实施顺序

1. 原生层（§5.1）→ 平台 API（§5.2）；
2. Dart 状态机与密码存储（§5.3 / §5.4 / §5.5）；
3. UI 重排（§5.5 / §6）与文案（§5.6）；
4. 测试（§8）→ `flutter analyze` → 三包测试 → 构建装机 → 真机验收（§9）；
5. 文档回填：`devdocs/PROGRESS.md` 追加流水、`devdocs/design/03-external-reference-notes.md` 检索留痕、`devdocs/IMPLEMENTATION_PLAN.md` 补范围、`devdocs/HANDOFF.md` 交接更新。

> 一次做完：§5.1–§5.6 与 UI 整合互相依赖，分开做中间态更难测。

---

## 12. 参考项目检索留痕（AGENTS.md §5 步骤 2）

| 来源 | 结论 | 可借鉴 |
|---|---|---|
| `a7c-lut-studio` `MainActivity.java:480–492` | `onUnavailable` 归因为「密码不对 / 热点未启动 / **你取消了授权提示**」三选一；5 GHz 失败回退不限频段重试 | 是（失败分流文案依据） |
| `SonyCompanion` `docs/ARCHITECTURE.md:110` | AES 加密存密码，读到 legacy plaintext 自动升级 | 是（旧键迁移是成熟做法） |
| `SonyCompanion` `CameraConnectionController.kt` | 无超时 `requestNetwork` + cancellation 注销 | 是（与现有无超时重载一致） |
| 其余参考项目 | 未命中「一键连接 UI 整合」现成方案 | 否 |

---

## 13. 文档与规则回填

1. 本文按 `devdocs/README.md` §1 编号规则命名（两位数字序号前缀）；
2. `devdocs/README.md` 索引表新增本文，并新增「§1 文档编号规则」；
3. `AGENTS.md` §4 增加编号约定，使日后新建 `devdocs/` 文档一律带序号；
4. `devdocs/PROGRESS.md` §7 按 append-only 追加一条流水。

---

## 14. 路 3：不弹框恢复（D33，2026-12-31 实施）

### 14.1 为什么改

长连复测与 6.5 h 观察日志（`50ni-priority-test-1237.log`）证明，切网是荣耀 ROM 自己的选网链发起的：`HwAutoConnectManager: MSG_RECV_NETWORK_DISCONNECTED` → `Set the target BSSID` → `WifiNetworkSelector: netId = 8, SSID = "he"` → `connectFromUser = false` → `CMD_START_CONNECT`。`WifiConnectivityMonitor` 还明确盯着本 App（`handleForegroundAppChanged, current package: dev.fiftyni.image`），并周期性评估 `isSatisfiedWifiHandoverCondition`（13:15–19:14 共 8 次，均因 `target ap is not exist` 未切）。

**App 侧没有任何 API 能命令 ROM 别切**（`NetworkRequest` / `WifiLock` / 哨兵 / ping 保活都不在这条链上），所以路 3 不追求「阻止切换」，而是让**切走之后能无感恢复、尽量不再弹确认框**。此前 `onLost` 直接 `requestViaSpecifier`，每次弹 `NetworkRequestDialogActivity`，无人点就 `join timeout`（05:45 三次重抢全失败）。

### 14.2 分级恢复阶梯

| 级 | 动作 | 是否弹框 | 依据 |
|---|---|---|---|
| ① 观察窗口 | 退避延迟（1.5→3→6→12→24 s，上限 30 s）到期后**先检查** `currentWifiSsid()`；系统已自己回连 → 只 `bindCurrentWifiNetwork()` + 发 `camera_ready` 让 Dart 重新握手，`reacquireAttempts` 归零 | 否 | 把退避从「弹框前等待」改成「观察窗口」 |
| ② 已存网络 | `tryEnableSavedNetwork(target)` 静默 `enableNetwork(netId, true)`，成功则再观察 `RECOVERY_OBSERVE_MS = 2 s` | 否 | ALS `MainActivity.java:659–663`；Android 10+ 可能受限，失败即落 ③ |
| ③ 最后手段 | `releaseSilentRequest()` + `requestViaSpecifier(...)`（沿用已批准 specifier） | **可能** | 仅此一级会弹 `NetworkRequestDialogActivity` |

`scheduleReacquire()` 仍以 `joinInFlight || reacquireRunnable != null` 去重；② 的观察 runnable 也复用 `reacquireRunnable`，不会与 4 s 哨兵并发。

### 14.3 连上后静默登记

`onAvailable` 成功后调 `registerCameraSuggestion(ssid, password)`：API 29+ 用 `WifiManager.addNetworkSuggestions()` 把相机热点登记成系统已知候选，**不启动任何 Activity**（区别于 `openWifiAddNetworks`）。目的是让 ROM 的选网器在重新评估时把相机热点当合法候选，从而自己切回来。按 SSID 用 `suggestion_registered:<ssid>` 幂等，状态码写进 `detail` 的 `suggestion=` 字段（荣耀会丢第三方 `Log.d`）。

> 这是**新设计**：参考项目只提供「一次性登记 + 已存网络回连」思路（ALS），没有静默 suggestion 登记。它不强制连接（不替代 specifier），副作用与 ROM 是否采纳均待实测。

### 14.4 耗尽后的兜底

达 `MAX_REACQUIRE_ATTEMPTS` 时：一次性 `openWifiAddNetworks(ssid, cameraPassword)`（普通 WLAN 设置页，非确认框，`registrationOffered` 保证只一次）+ 发 `reacquire_exhausted`。Dart 侧新增该事件分支，状态条给一句「已尝试自动恢复连接：请在系统 WLAN 设置里选择相机热点」，不弹框、不做无效重抢。

### 14.5 明确不做的取舍

- **不加 `Network.bindSocket()`**：Dart 传输是纯 `dart:io` Socket，进程级 `bindProcessToNetwork(network)` 已覆盖（等价 SC 的 `network.socketFactory`）。
- **不加回「在系统设置登记一次」UI 按钮**（D32 已删，用户决策）：登记由原生在连上后静默完成，耗尽时由原生直接带用户去设置页。
- **不改系统设置键**（`wifi_ap_manual_connect` / `wifi_to_pdp` / 接入点优先级）：属路 1/2 范畴，本轮不动。

### 14.6 改动与验证

`CameraPlatformPlugin.kt`（字段 `savedNetworkReuseTried` / `registrationOffered` / `suggestionStatus`、`registerCameraSuggestion()`、`runRecoveryStep()`、重写 `scheduleReacquire()`、`detail` 增 `suggestion=`、常量 `RECOVERY_OBSERVE_MS` / `KEY_SUGGESTION_REGISTERED_PREFIX`）、`camera_platform.dart`（事件类型注释）、`connection_controller.dart`（`reacquire_exhausted` 分支）、`connection_controller_test.dart`（新增 1 用例）。

离线验证：`flutter analyze` 全仓无问题；`app` 66/66、`camera_platform` 15/15、`protocol` 139/139、`protocol_replay` 9/9、`device` 5/5；`flutter build apk --debug` 通过（Kotlin 编译通过）。

### 14.7 C 待实测（由用户执行并回填）

1. 连上后 `suggestion=` 状态码是否为 `0 (STATUS_NETWORK_SUGGESTIONS_SUCCESS)`，系统是否弹出建议网络通知；
2. ROM 切走后，分级恢复 ①/② 能否在系统自己回连时无弹框恢复；
3. Android 12 上 `tryEnableSavedNetwork` 的 `enableNetwork` 是否真的可用（大概率受限）；
4. 5 次耗尽后跳 WLAN 设置页是否比无人确认的 specifier 对话框更可用；
5. `camera_ready` 补握手后取景是否自动恢复（不重复建会话）。

---

## 15. 真机复盘：点两次才发现相机 / 连不上（2027-01-01，决策 D37）

### 15.1 三条硬事实

| # | 事实 | 证据 |
|---|---|---|
| 15.1.1 | `DI1776D531` 是**框架给本 App 网络请求起的内部 configKey**，不是相机热点名 | `configKey=DI1776D531 uid=10244 name=dev.fiftyni.image`；相机真实 SSID 由 `mUserApprovedAccessPointMap {dev.fiftyni.image=[AccessPoint: DIRECT-auE1:ILCE-7C, 76:7a:90:0c:cf:81, 2]}` 与 `NETWORK_CONNECTION_EVENT … "DIRECT-auE1:ILCE-7C"WPA_PSK` 两处互证。→ §14.7 的「suggestion 显示为 DI1776D531，存疑」到此更正：**不是 SSID 不匹配** |
| 15.1.2 | **系统扫描缓存会过期十分钟**，被限流的 `startScan()` 原样返回它 | `cmd wifi list-scan-results` 全部条目 `Age(sec)=613`；旧实现「等 1.5 s 读一次」于是把「相机就在附近」报成「没有热点」 |
| 15.1.3 | 复现那一刻**相机热点根本没有广播** | 强制 `cmd wifi start-scan` 后扫描结果为空，BSSID `76:7a:90:0c:cf:81` 缺席；12:29:36 与 23:26:42 两次 `ASSOCIATION_REJECTION statusCode: 16` 是相机侧拒绝关联 |

### 15.2 改动

| 层 | 改动 | 目的 |
|---|---|---|
| 原生 | 扫描改**轮询式**（400 ms × 15 次，结果集变化即提前返回） | 不再把十分钟前的旧缓存当结果 |
| 原生 | 扫描结果附带 `bssid`；`onAvailable` 后记住相机 BSSID | 相机改名 `DIRECT-<随机>` 后仍能认出它 |
| 原生 + 平台层 + 桥接 | 新增只读 `listRememberedSsids` / `cameraBssid` | 让 Dart 知道「我们记得相机的 SSID / BSSID」 |
| Dart | `probeCamera` 扫描为空时，用**已记住的相机 SSID** 直接发起 specifier | **第一次点按就应当连上**（系统自己会去找 AP） |
| Dart | `scanWifi` 额外接受「BSSID == 上次连过的相机」的热点 | 相机改名仍认得出 |
| UI | 密码框 `autocorrect: false` + `enableSuggestions: false` + 「显示密码」开关 | 密码区分大小写，不能让输入法改写（真机出现过 `fUp6t9me` → `fUp6T9me`） |

### 15.3 待用户实测

1. 相机开启热点并停在等待连接界面 → 点一次「连接」→ 系统确认框点「连接」→ 是否一次连上（不再需要点第二次）；
2. 密码框点「显示密码」逐字核对相机屏幕上的密码（大小写必须一致）；
3. 若仍报「未检测到相机热点」，先确认相机热点是否在广播：`adb shell cmd wifi list-scan-results | findstr 76:7a`。

## 16. 系统确认框被关掉时的「快速失败」（D40）

### 16.1 现象与根因

2027-01-01 01:05 复测：点「探测相机」→ 系统确认框弹出 → 用户把它关掉 → **App 冻结 59 秒**才报失败。中间状态条一直写「连接 Wi-Fi「DIRECT-auE1:ILCE-7C」…（请在弹出的系统确认框中点「连接」）」，所有按钮禁用。

时间线（logcat）：

| 时间 | 事件 |
|---|---|
| 01:05:20.054 | 系统启动 `com.android.settings/.wifi.NetworkRequestDialogActivity`（确认框） |
| 01:05:21.673 | 确认框消失、焦点回 App；**全程没有任何关联动作**（无 `prepareForForcedConnection` / `ASSOCIATION`），即用户没点确认 |
| 01:05:21–01:06:20 | App 停在 `preparing`，界面全灰、按钮全禁用（用户感知＝卡死） |
| 01:06:20.105 | 原生 60 s 截止：`specifier join timeout for DIRECT-auE1:ILCE-7C (join_failed)` |

两个缺陷：

1. **死等满 60 s**：确认框属于 Settings 应用，用户关掉它时**框架不会回调 `onUnavailable()`**（本 ROM 实测），App 只能等自己的截止时间。
2. **文案在骗人**：截止后原生报的是 `join_failed`，Dart 把它渲染成「已检测到相机热点…：请在弹出的系统确认框中点「连接」」——可那个框早没了；而弹框本身在相机没开机时显示的是**「找不到设备。请确保设备已开启并可连接到网络。」**，按钮只有「取消 / 重试」，**根本没有「连接」**（01:16 截图）。

### 16.2 改动

| 层 | 改动 | 目的 |
|---|---|---|
| Dart | `joinWifi` 把平台调用与一个「取消信号」用 `Future.any` 赛跑；信号由 `onAppResumed()` 触发 | 用户关掉确认框 → 立刻收场 |
| Dart | 新增可注入的 `joinCancelGrace`（默认 6 s）：回到前台后等这么久，再复查手机是否已在相机热点上 | 覆盖「用户已确认、正在关联」的那几秒，不误杀正常连接 |
| Dart | 取消**不算失败**：不清密码、不弹重输框、不计失败次数；状态条给一句「已关闭系统确认框，未开始连接相机热点：请重新点「连接」」 | 取消 ≠ 密码错 |
| 原生 | 截止时间到**且热点一直看得见** → 单独报 `timeout`（不再混用 `join_failed`） | 让 Dart 能区分「连不上」与「没确认」，文案才对得上 |
| Dart | 超时文案改为「系统确认框未确认或相机无响应，请重新点「连接」并留意弹出的确认框（密码已保留）」 | 不再让用户去找一个不存在的「连接」按钮 |
| Dart | 等待中与失败文案补「提示找不到设备时请先让相机开机」 | 与弹框的实际措辞对齐 |

### 16.3 真机验证（2027-01-01 01:17，AI 抓 logcat + 截图）

1. 点「探测相机」→ 01:17:25.851 系统确认框弹出（画面：底部长条「找不到设备。请确保设备已开启并可连接到网络。」+「取消 / 重试」）；
2. 点「取消」→ 状态条立刻变为「已关闭系统确认框，未开始连接相机热点：请重新点「连接」」，阶段回到 `idle`，「探测相机 / 指定 Wi-Fi / 连接」恢复可点；
3. 同样的操作在修复前要等满 60 s（01:06:20 才报失败）。

> 相机的**连接成功**路径仍待用户实测：验证时相机热点已不在广播（扫描结果里没有 `DIRECT-…:ILCE-7C`）。

## 附录 A · 真机证据时间线（2026-12-31）

| 时间 | 事件 |
|---|---|
| 05:43:17 | 连上 `DIRECT-auE1:ILCE-7C`（5 GHz，192.168.0.7/16），`WifiLock` 生效，取景 66 ms 轮询正常 |
| 05:45:20 | 掉线（123 s）：`updateNetworkScore → Score(0)`、`CMD_START_CONNECT nid=8`、`locally_generated=1`、`isWiFiProSwitchOnGoing=true` |
| 05:45:30/34/38 | 自动重抢 3 次，每次弹确认框无人点 |
| 05:45:58 | `join timeout (join_failed)`，之后恒在家 Wi-Fi `he` |
| 掉线后 4 min | 相机热点 `DI1776D531` 仍在扫描结果（−58 dBm），App 仍显示 `192.168.122.1:15740` → **相机没关 Wi-Fi** |
| 10:57:00–10:57:38 | 38 s 内 6 次 specifier `REGISTER/RELEASE`（id 2858→2865）→ 重抢风暴 |
| 10:57 | `fifty_ni_image.xml` 仅 `suggestion_ssid` / `suggestion_password=fUp6t9me` / `initiator_guid`，无 `wifi_password:` 键 |

## 附录 B · 术语与字段

| 项 | 含义 |
|---|---|
| `WifiNetworkSpecifier` | Android 指定 SSID 请求网络的主路径，每次请求弹系统确认框 |
| `join_failed` | 当前 `joinOutcome` 的失败 reason，判据仅「热点在扫描结果里」 |
| `authError` | 本设计新增的 `detail` 字段，认证失败广播确证时置 1 |
| `attempts` | 本设计新增的 `detail` 字段，同一 SSID 连续失败次数 |
| `reacquire_exhausted` | 本设计新增 EventChannel 事件，重抢达上限后通知 Dart |
| `wifi_password:<ssid>` | 当前密码键；`suggestion_ssid`/`suggestion_password` 为旧版孤儿键 |
| `cameraWifiNetworks` | UI 默认列出的「疑似相机 Wi-Fi」子集 |
| `phase` | 连接页阶段（`preparing` / `connected` 等） |

## 附录 C · devdocs 编号规则（详见 `devdocs/README.md` §1）

1. `devdocs/` 下所有 `.md`（含 `design/` 子目录）文件名以两位数字序号开头；同目录内按首次纳入时间递增；
2. 现存未带序号文档按时间补号对照表执行（本次仅落规则与对照表，不执行重命名）；
3. `design/00–04` 已符合规则；`design/05` 历史占用已迁出，本文件复用。
