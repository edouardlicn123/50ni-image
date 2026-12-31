# 06 · 连接稳定性 FAQ 与菜单设计

> 新建于 2026-12-31。用户指派：在三横线菜单里加入 FAQ 子菜单，并把「荣耀手机持续自动切 Wi-Fi」的解决方法写成教程。
> 本文件是**开发文档 + 教程正文母本**；App 内 FAQ 页展示的是本文件 §4 的精简版，两者内容必须同源。
> 章节编号遵循 `devdocs/README.md` §1.1 第 4 条；文件名序号 `06` 为 `design/` 当前最大序号 05 +1。

## 1. 背景：为什么要做 FAQ 而不是继续改系统设置

1. 2026-12-31 真机排查确认，切网由**荣耀 ROM 的智能选网服务**发起：`HwAutoConnectManager` → `WifiNetworkSelector: netId=8 SSID="he"` → `connectFromUser=false` → `CMD_START_CONNECT`。App 的 `NetworkRequest`、`WifiLock`、哨兵、ping 保活都不在这条决策链上。
2. 路 3（分级恢复 + 静默登记）已实测：连上相机后仅保持 **2 分 3 秒**，ROM 主动切回 `he`；`tryEnableSavedNetwork` 被 `getConfiguredNetworks not allowed for uid=10244` 拒绝，只能落到 specifier，弹出 `NetworkRequestDialogActivity`；耗尽后跳 WLAN 设置页因 App 在后台被 `Background activity start ... result: 102` 拦下。详见 `PROGRESS.md` §7 末条流水。
3. 系统侧设置分三档权限（`Settings.System` 可申请写、`Settings.Global` 只读、优先级/连接方法界面无公开 API），App **做不到一键改好**，且「手动连接」有全机副作用。因此把可操作的步骤写成用户可查的教程，是比继续在 App 里猜 ROM 行为更稳妥的兜底。
4. 本轮**不改系统设置键、不改路 1/2/3 的代码逻辑**，只新增只读的 FAQ 载体。

## 2. 参考项目经验检索（AGENTS.md §5 步骤 2 留痕）

| 检索对象 | 命中 | 可借鉴 / 不可借鉴 |
|---|---|---|
| `G:\git\phonekit`（UI 基座） | 未命中 FAQ / 帮助页组件 | 不可借鉴：无现成页面；仍复用其 `ThemedAppBar` / `L10n` / 主题 |
| `G:\git\SonyCompanion` | 未命中（仅字体等二进制文件命中关键词） | 不可借鉴 |
| `G:\git\a7c-lut-studio` | `README.md` / `AI_DEPLOY.md` 有安装说明文字，非 App 内帮助页 | 仅形式参考：图文步骤的组织方式；不引入代码或资源 |
| `G:\git\sevensee` | `docs/INSTALL_GUIDE.md` + `docs/guide-images/09-android-wifi-device.png` | **形式可参考**：图文安装引导的分步结构；本项目许可未核实，不引用其代码、文案或图片 |
| `G:\git\imedecode\docs`、协议事实库 `G:\git\sony-camera-protocol` | 未命中帮助页/教程实现 | 不可借鉴；教程中的 ROM 结论来自本仓库真机日志，不来自协议资料 |
| `G:\git\a7c_custom_lut` | 未命中 | 不可借鉴 |

结论：**已检索 6 处，无「App 内 FAQ 页面」的实现经验**；仅 `sevensee` 的图文引导形式可作分步结构参考，未引入任何参考项目的代码、注释、文案或资源。教程内容的事实依据全部来自本仓库 `PROGRESS.md` §7 与真机日志。

## 3. 菜单与页面形态

### 3.1 为什么不是真正的「二级菜单」

1. 现有 `connect_page.dart:243` 使用 `PopupMenuButton<String>`，`itemBuilder` 只接受一维 `PopupMenuEntry` 列表；Flutter 的 `PopupMenuButton` **不支持嵌套二级菜单**（`PopupMenuEntry` 无 children 语义，嵌套 `PopupMenuButton` 会破坏弹层焦点与 `onSelected` 分发）。
2. 原始 `widget_test.dart` 断言 `find.byType(PopupMenuItem<String>), findsOneWidget`；`design/05` §6.1 原写「仅『忘记相机密码』」。加项必须同步改这两处（现已改为 3 项，见 §3.2）。
3. 因此「FAQ 子菜单」实现为：**三横线菜单项「常见问题」→ `Navigator.push` 进独立 FAQ 页 → 页内问题列表默认全部折叠 → 点条目展开答案**。层级感放在 FAQ 页内部，不塞进弹层。
4. 用户 2026-12-31 23:43 追加：FAQ 保持「一页 + 折叠答案」，菜单再加「设置」与「主页」两项；「忘记相机密码」从菜单**移入设置页**，「主页」是入口的正式名称。
5. **2027-01-01 D39 更新**：这三个入口由「右上角三横线菜单」改为「**底部导航栏**」（由 `HomeShell` 承载，三个栏目原地切换）；本页的 FAQ 内容与 §4 教程正文**不变**。结构规格见 `design/08-bottom-navigation-shell.md`。

### 3.2 结构规格

| # | 层级 | 规格 |
|---|---|---|
| 3.2.1 | 底部导航栏 | **三项，自左而右**：「主页」/「设置」/「常见问题」（D36 顺序；**D39 由右上角三横线菜单改为底部导航栏**），由 `HomeShell` 承载，**AppBar 右上角不再有三横线**。「忘记相机密码」在设置页内 |
| 3.2.2 | FAQ 栏目 | `HomeShell` 的第三个目的地，**无自有 `Scaffold`/标题栏**（标题由壳给出）；内容为 `ListView` 问题卡片；`ExpansionTile` **默认全部折叠**，点开才渲染答案；**无**网络调用、**无**平台通道、纯静态内容 |
| 3.2.3 | 问题条目 | 标题 + 一行摘要 + 展开后的分步教程；正文用 `SelectableText` 便于复制 SSID 与设置项名称 |
| 3.2.4 | 设置栏目 | `features/settings/settings_page.dart`：`HomeShell` 的第二个目的地，**无自有 `Scaffold`/标题栏**；内容为两张卡片 `ListTile` —— 「忘记相机密码」（回调由壳注入，静默无提示）、「主题设置」（显示当前配色名，点击弹选择器） |
| 3.2.5 | 主题设置 | 复用 phonekit 的 `AppTheme.presets`（6 个配色）与 `ThemeController.instance.apply()`；**不直接调用** `pickTheme`（见 §3.4） |
| 3.2.6 | 主页入口 | 「主页」= `HomeShell` 的第一个目的地（连接栏目 `ConnectPage`）；切换是**原地切栏**，连接状态不重置（D39）；从取景页等 push 出去的页面回根靠系统返回键 |
| 3.2.7 | 文案 | 短标签（标题、按钮、摘要）进 `app/lib/l10n/tables.dart` 的英文映射；**长正文暂仅中文**，`tr()` 缺失时回退源文本，已在 §6 记为待办 |
| 3.2.8 | 依赖方向 | `connect_page.dart` import `features/faq`/`features/settings` 属页面导航，与既有 `import '../liveview/live_view_page.dart'` 同构；设置页的忘记密码用 `Future<void> Function()` 回调注入，**不依赖** `data/connection_controller.dart` |

### 3.3 与设计 05 的关系

`design/05` §6.1 第 1 条由「仅『忘记相机密码』」修订为「『主页』/『设置』/『常见问题』三项」（D36 顺序），再由「右上角三横线菜单」修订为「**底部导航栏**」（D39，壳结构见 `design/08`）；其余收起态/展开态规格（状态按键条、上列三圆角矩形、热点列表常显、统一「连接」长条）**不变**。`design/05` §5.5 关于「忘记相机密码」只需选项、不要提示的约定不变，只是位置从菜单移到设置页。

### 3.4 不使用 phonekit `pickTheme` 的原因（真机/离线实测）

`phonekit/lib/src/widgets/theme_picker.dart` 的 `_ThemeDots` 用 `SizedBox(width: 58)` 包 `Row`，内部 3 个 16px 圆点各带 5px 右 margin，共需 63px → **RenderFlex 溢出**。离线 widget test 中打开该选择器会抛 6 个异常（6 个预设各一次），真机 debug 构建也会出现溢出提示。本项目**不修改 UI 基座**，改为复用其 `AppTheme.presets` / `ThemeController` 事实、自绘无圆点的极简 bottom sheet（`_showThemePicker`）；该缺陷已记入 §6.3 风险。

## 4. 教程正文（母本）

### 4.1 条目一：为什么手机总会自动切回家里 Wi-Fi？

**现象**：连上相机热点后，取景正常、状态显示「握手成功」，过约 2 分钟突然断开；系统弹出「要与50ni-image搭配使用的设备」确认框，没人点就超时，取景失败。

**原因**：不是相机关了热点，也不是 App 的密码或协议出错，而是**荣耀/华为系 ROM 的智能选网**把没有互联网能力的相机热点判定为低分网络，自动切回已保存、能上网的家里 Wi-Fi。真机证据：

- `CMD_START_CONNECT my state L3ConnectedState nid=8` 后紧跟 `wpa_supplicant: CTRL-EVENT-DISCONNECTED ... reason=3 locally_generated=1`，`connectToNetwork he`；`nid=8` 就是家里 Wi-Fi `he`（已保存网络）。
- 系统选网日志 `HwAutoConnectManager` → `WifiNetworkSelector: netId=8 SSID="he"` → `connectFromUser=false`，说明**不是用户或 App 发起的切换**。
- App 重抢时系统曾短暂连回相机热点，但 **230 ms 后**立刻 `Connect to "he" ... from "DIRECT-auE1:ILCE-7C"`，属 ROM 层硬干预。
- 相机热点在切走后仍在扫描结果中（界面显示「信号强」），DHCP 租约 86400 s，不是租约到期。

#### 4.1.1 解决步骤（按推荐顺序，先做第 1 步）

**第 1 步 · 让家里 Wi-Fi 退出自动选网（机制上最有效，待实测）**

打开「设置 → WLAN」，长按或点开已保存的家里 Wi-Fi（本机为 `he`），选择「取消保存」或关闭「自动连接」。拍摄时也可以直接关掉路由器电源。

原理：ROM 只在**有候选网络**时才发起 `CMD_START_CONNECT`；把唯一的高分候选去掉，网络选择器就没东西可选。好处是只针对具体 SSID、拍完可一键恢复、不影响连新网络、不需要任何系统权限。

**第 2 步 · 关掉智能选网相关开关（已实测：单独做不够，但建议作为前置检查）**

- WLAN 页 →「网络加速」→ 关闭；
- 「更多 WLAN 设置」→「WLAN+」→ 关闭（部分机型该开关为灰色）。

本机这两项**都已关闭，仍然切网**，说明还有另一套服务在工作，别把希望全押在这两个开关上。

**第 3 步 · 调高相机热点的接入点优先级（效果待验证）**

「设置 → WLAN → 更多 WLAN 设置 → 接入点优先级设定」，把相机的 `DIRECT-xxxx:ILCE-7C` 调到最高，把家里 Wi-Fi 调低。

本机曾把相机热点优先级从 1 调到 10，但**那轮复测手机全程连在 `he` 上、根本没连过相机热点**，所以这个调整是否有效**尚无结论**，需要按 §4.1.3 重新验证。

**第 4 步 · 把「设置网络连接方法」改成「手动连接」（未实测，有副作用）**

「设置 → WLAN → 更多 WLAN 设置 → 设置网络连接方法」里有「自动连接 / 手动连接 / 总是询问」；本机原本是**自动连接**（`system/wifi_ap_manual_connect=1`）。改成「手动连接」理论上能阻止 ROM 自动切网，但**全机连任何 Wi-Fi 都要手动**，影响日常使用，建议只在拍摄时用、拍完改回。

**第 5 步 · 阻断 Wi-Fi→蜂窝那条路（可选）**

开飞行模式后再手动打开 Wi-Fi，可砍掉「Wi-Fi 切到蜂窝数据」的 handover（`system/wifi_to_pdp=1` 相关）。但对本机实测的「Wi-Fi → 另一个 Wi-Fi」切换**没用**，别指望它单独奏效。

#### 4.1.2 已知做不到的事

- App **不能**替你改上面这些系统设置：优先级界面与「设置网络连接方法」没有公开 API，`Settings.Global` 的 ROM 私有键需要系统签名权限。
- App 内的分级恢复（路 3）已实测：观察窗口等不到系统自己回连、「已存网络静默回连」被系统拒绝、最后只能发 specifier 弹确认框。所以**教程里的系统设置步骤不能省**。
- 弹出确认框时请**点「连接」**；放着不管必然超时（本机 5 次重抢全部 `join timeout`）。

#### 4.1.3 怎么验证改好了

1. 相机开机并开启「连接至智能手机 / 电脑」的热点；
2. 在 App 里连上相机，进入取景；
3. **保持 5 分钟不操作**，看状态条是否仍为「握手成功 / connected」、取景画面是否持续；
4. 若中途又弹「要与50ni-image搭配使用的设备」，说明还有候选网络在抢，回到第 1 步把家里 Wi-Fi 彻底移出自动连接；
5. 拍完把「取消保存」的家里 Wi-Fi 重新连回，或把「手动连接」改回「自动连接」。

### 4.2 条目二：「要与50ni-image搭配使用的设备」是什么？

这是 Android 系统（本机为 `com.android.settings/.wifi.NetworkRequestDialogActivity`）在 App 请求连接**指定 Wi-Fi 网络**时弹出的授权确认框，不是本 App 自己的对话框。

- **首次连接**出现一次是正常流程，点「连接」即可，系统按「App + 热点」记住这次批准。
- **切走之后再次出现**，说明 App 正在重新抢回相机热点；点「连接」能拉回链路，但荣耀 ROM 可能立刻又切走（本机实测 230 ms），所以根治仍要看条目一。
- 一直不点会等到 `join timeout`，状态条报「相机网络已断开」；这时按教程条目一处理，再回 App 点「连接」。

### 4.3 进阶：开发者核对（不要求普通用户操作）

连上 adb 后可只读核对（不写入任何设置）：

```
adb shell settings get system wifi_ap_manual_connect     # 1 = 自动连接
adb shell settings get system wifi_to_pdp                # 1 = 允许切到蜂窝
adb shell settings get system smart_network_switching    # 0 = 已关
adb shell settings get global hn_wifipro_enable         # true = 底层选网服务仍在
adb shell dumpsys wifi | grep -E "mWifiInfo SSID|WifiNetworkSuggestionsManager"
adb logcat -v threadtime | grep -E "CMD_START_CONNECT|WifiNetworkSelector|HwAutoConnectManager"
```

这些键与结论已回填 `G:\git\sony-camera-protocol\docs\09-connection-layer.md` §3.2 / §3.3 / §7 / §8 与 `docs\10-hardware-and-verification.md` §7。**不要**用 `settings put` 改 `Global` 表键。

## 5. 改动清单（本轮落地）

| # | 文件 | 改动 |
|---|---|---|
| 5.1 | `app/lib/features/faq/faq_page.dart`（新增） | 静态 FAQ 数据 + 列表页 + 展开式教程详情；无网络/平台通道；**D39 后降级为栏目内容**（去掉自带 `Scaffold`/标题栏） |
| 5.2 | `app/lib/features/settings/settings_page.dart`（新增） | 设置页：「忘记相机密码」（回调注入、静默）+「主题设置」（`AppTheme.presets` + `ThemeController` + 自绘 `_showThemePicker`）；**D39 后降级为栏目内容**（去掉自带 `Scaffold`/标题栏） |
| 5.3 | `app/lib/features/connect/connect_page.dart` | 菜单三项，顺序 `home` / `settings` / `faq`（D36）；`_onMenuSelected` 三分支（push FAQ 页 / push 设置页 / `popUntil(isFirst)`）；`_forgetCameraPassword` 保留为设置页回调；**D39 后三横线菜单与上述三分支整体移除，改由 `HomeShell` 的底部导航栏承担** |
| 5.4 | `app/lib/l10n/tables.dart` | 增「常见问题 / 设置 / 主页 / 主题设置」等短标签的英文映射 |
| 5.5 | `app/test/widget_test.dart` | 菜单断言改 `findsNWidgets(3)`；原「菜单忘记密码」用例改为「设置页忘记密码」；新增 FAQ 折叠断言、主题选择器与切换用例、主页入口用例 |
| 5.6 | `devdocs/design/05-connection-experience-redesign.md` | §6.1 第 1 条菜单规格修订 |
| 5.7 | `devdocs/README.md` | §2 索引加 06 行 |
| 5.8 | `devdocs/design/03-external-reference-notes.md` | 追加本轮参考项目检索留痕 |
| 5.9 | `devdocs/PROGRESS.md` | §4 决策（D34 / D35）、§7 流水、§3 标注待用户实机确认 |

## 6. 验收与风险

### 6.1 离线验收

1. `flutter analyze`（app + camera_platform）无问题；
2. `app` / `camera_platform` 的 `flutter test` 全绿；纯 Dart 包 `dart test` 不受影响（本轮未改）；
3. `git diff --check` 无新增空白错误。

### 6.2 真机验收（待用户）

1. 底部导航栏出现三项且顺序为「主页 / 设置 / 常见问题」，点「常见问题」**原地切到** FAQ 栏目（D39；原先的三横线菜单已移除，完整清单见 `design/08` §4.2）；
2. FAQ 页**所有答案默认折叠**，点问题才展开，正文可复制、不溢出；
3. 点「设置」进设置页：两项齐全；点「忘记相机密码」静默无提示；点「主题设置」弹配色列表、选中后 App 配色即时变化；
4. 点「主页」**原地回到**连接栏目且连接状态不重置；从取景页等 push 出去的页面靠系统返回键回连接栏目（D39）；
5. 按 §4.1.1 第 1 步执行后，连相机保持 ≥5 min 不掉线（**本轮未验证，AI 不声称真机通过**）。

### 6.3 风险与待办

1. **长正文暂仅中文**：`tr()` 缺失回退中文，英文环境下 FAQ 正文仍显示中文；后续可拆条补英文映射。
2. **教程里第 1/3/4 步都标了「待验证」**，不得在 UI 上写成「修复」或保证有效；措辞保持「建议 / 实测记录」。
3. 优先级 1→10 的可逆调整仍留在系统里，**尚未还原**；按 §4.1.1 第 3 步复测后再决定是否还原。
4. FAQ 是静态内容，日后 ROM 行为或设置路径变化需同步改 §4 与 App 内文案（同源约束见文件头）。
5. **phonekit `pickTheme` 的 `_ThemeDots` 溢出**属 UI 基座既有缺陷（§3.4），本项目绕开而不修改基座；日后基座修复后可评估改回 `pickTheme`。
6. D39 后「主页」是底部导航的第一个目的地（原地切栏，不再是菜单项）；从取景页这类 push 出去的页面回根靠系统返回键。
