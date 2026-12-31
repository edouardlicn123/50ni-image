# 10 · 相机连接设置页、50ni 顶栏与连接状态灯（详细计划 / D42）

> 状态：**已实现（2027-01-01，决策 D42）：方案 A；相机名称 = 日后手机端手工输入的用户备注名（与相机 `DeviceInfo.model` 无关）**。离线回归与装机启动已通过，**真机验收待用户回填 §7**；D42 流水见 `devdocs/PROGRESS.md` §4/§7。
> 用户需求：①增加一个相机设置页，图标是相机；②将现在首页的内容移动到相机连接设置页；③将标题改为 50ni，改到左上角；④连接状态以红/绿灯显示在 logo 旁边，显示未连接或当前相机 Wi-Fi 名称或相机名称（保留后期设置扩展位），点击一下直接连上次连接的相机（换 Wi-Fi）。

## 1. 现状事实（只读核查）

| 位置 | 现状 |
|---|---|
| `app/lib/home_shell.dart`（D39，129 行） | 全 App 唯一 `Scaffold`；`ThemedAppBar(title: tr(_titles[_index]))`，标题居中，`_titles = ['连接相机','设置','常见问题']`；`IndexedStack` 三栏（常驻 `ConnectPage` + 惰性 `SettingsPage`/`FaqPage`）；底栏三目的地「主页/设置/常见问题」；壳持有 `ConnectionController` |
| `G:\git\phonekit\lib\src\widgets\themed_app_bar.dart` | 仅有 `title`（String，跑马灯）、`centerTitle`、`titleSpacing`、`actions`；**无 `leading` / 自定义 title widget**，无法把「50ni + 状态灯」放左上且紧邻 |
| `app/lib/data/connection_controller.dart` | 已有 `probeCamera()`（D37/D40 一次点按即连上次相机 Wi-Fi，扫描为空仍用记住 SSID；D40 关系统确认框快速失败）；持有 `cameraSsid`、`phase`、`isBusy`；**尚无相机名称 `DeviceInfo.model`** |
| `app/lib/services/camera_discovery.dart` | `DiscoveredCamera` 只有 `host/port/source`，相机型号来自协议层 `DeviceInfo.model` |
| `app/test/widget_test.dart` | D39 断言：3 个 `NavigationDestination`、`find.text('连接相机')` 标题、三栏切换，本轮需同步改写 |

## 2. 待用户拍板的 2 个选项（推荐为默认）

### 2.1 底栏形态

| 方案 | 底栏 | 主页内容 | 评价 |
|---|---|---|---|
| **A（推荐）** | 4 项：`主页 / 相机 / 设置 / 常见问题`，「相机」用 `Icons.camera_alt` | 轻量落地页：状态概览 + 「进入取景」 + 「打开相机连接设置」 | 字面满足「增加一个」，保留 D39 三栏，主页不空白；360dp 窄屏标签用短词 |
| B | 3 项：`相机 / 设置 / 常见问题`，原主页改名换内容 | 无「主页」栏 | 改动更小，但「主页」消失 |
| C | 保持 3 项，相机设置页从顶栏/取景页进入 | 原连接页留在主页 | 与需求②不符 |

**用户已拍板：A**。「主页」日后用于图片浏览，V1 先做轻量落地页（状态概览 + 跳「相机」连接设置入口），预留图片浏览扩展位。

### 2.2 状态灯与名称语义（用户已澄清）

- **颜色（严格红/绿两态）**：绿灯 = 与相机 PTP/握手已连通；红灯 = 未连通（含仅连了相机 Wi-Fi 但未握手、连接失败、连接中）。连接中附「连接中…」文案，不引入第三色，预留三态扩展位。
- **名称优先级**：**手机端手工输入的相机备注名**（日后功能，V1 为 null，预留 `cameraDisplayName` 字段与设置扩展位）＞ 当前相机 Wi-Fi SSID（如 `DIRECT-auE1:ILCE-7C`）＞「未连接」。**明确不读取相机的 `DeviceInfo.model`**——相机名称与相机本身无关，是用户在手机上起的名字。
- **位置**：「logo 旁边」= 顶栏左上「50ni」右侧紧邻（`[50ni] [● 名称]`），整体可点；长名 `Expanded + maxLines: 1 + ellipsis`，不挤走 50ni。
- **取景页**：V1 只在壳级顶栏显示（取景页是独立 push route）；预留把同一 `ConnectionStatusChip` 接到取景页 AppBar 的可能。

## 3. 参考项目经验检索留痕（§5 步骤 2）

| 来源 | 结论 | 可借鉴 |
|---|---|---|
| `phonekit`（可依赖 UI 基座） | `ThemedAppBar` 无 `leading`/自定义 title；`SurfaceCard`/`EmptyState`/`context.palette` 可用 | 壳级顶栏复用 `context.palette` 保持一致，**不把 50ni 业务写进 phonekit**（AGENTS §2.2） |
| `SonyCompanion`（GPL-3.0，只读） | 未命中顶栏红/绿灯换 Wi-Fi 组件；仅命中根导航壳（见 `design/03` D39 留痕） | 只借「壳级共享 chrome」思路，不抄代码 |
| 本仓库 D37/D39/D40 | 唯一 `Scaffold` 在 `HomeShell`；`probeCamera()` 已是一次点按连上次相机 | 直接复用，不重造连接流程 |

执行时把本节留痕追加到 `devdocs/design/03-external-reference-notes.md`。

## 4. 详细改动清单（按步骤，方案 A）

### 4.1 步骤 1 · 独立状态灯组件

新增 `app/lib/features/connect/connection_status_chip.dart`：

- `ConnectionStatusChip({required bool connected, required String label, required VoidCallback onTap, ...})`：8–10px 圆点（红 = `theme.colorScheme.error`，绿 = 绿色）+ `Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)`；外包 `InkWell`/`Semantics(button, label: '连接上次相机 Wi-Fi')`；`ValueKey('connection-indicator')`。
- 只接收纯状态与回调，不直接依赖 `LiveViewController`；预留 `VoidCallback? onSettingsTap`（后期多相机/设置入口），V1 不显示设置入口。

### 4.2 步骤 2 · 顶栏改为「50ni」左上 + 状态灯

`app/lib/home_shell.dart`：

- 不再用 `ThemedAppBar`，改壳级顶栏，复用 `context.palette.navStart/navEnd/navAccent` 与 2px 底边线、状态栏 `SystemUiOverlayStyle.light`，视觉与 D39 一致。
- 左起 `Row`：`Text('50ni', titleLarge/white)` + `SizedBox(width: 12)` + `Expanded(child: ConnectionStatusChip(...))`；无居中标题。
- 监听 `_controller`，切栏不重建控制器，状态灯全 App 各栏目常驻一致。

### 4.3 步骤 3 · 底栏 4 目的地 + 原首页内容搬家

- `NavigationBar` 4 目的地：`主页`（`home_outlined`/`home`）、`相机`（`camera_alt_outlined`/`camera_alt`，label `tr('相机')`）、`设置`、`常见问题`。
- `IndexedStack`：`HomeOverviewPage`（新增轻量落地页）/ `ConnectPage`（原样搬入「相机」连接设置页，保留 `probeOnStart` 与共享 `_controller`）/ 惰性 `SettingsPage` / 惰性 `FaqPage`。
- `HomeOverviewPage` 用 phonekit `SurfaceCard`/`EmptyState`：状态概览 + 「打开相机连接设置」按钮（切 index 1），**预留日后图片浏览区域**；不直接导入 `features/liveview`，避免 features 间依赖。
- `ConnectPage` 页内若有「连接相机」大标题与顶栏重复，收敛为分区标题；「进入取景」保留在「相机」连接设置页。

### 4.4 步骤 4 · 状态数据与「点一下换 Wi-Fi」

`app/lib/data/connection_controller.dart`：

- 新增 `String? cameraDisplayName`（**手机端手工输入的备注名**，V1 恒为 null，日后由设置入口写入；与 `DeviceInfo.model` 无关）、`bool get isCameraConnected`（以 `phase == ConnectionPhase.connected` 为准，避免仅连热点误报绿灯）、`String get connectionLabel`（`cameraDisplayName` > `cameraSsid` > 「未连接」；连接中「连接中…」）。
- 新增 `reconnectLastCamera()`：优先取 `_rememberedCameraSsid()` 与已存密码 → `prepare()` → `joinWifi(ssid, password)` → `discoverAfterJoin()`，跳过 SSDP/扫描直接换到上次相机 Wi-Fi；沿用 D40 关系统确认框快速失败；无记住 SSID 时落到「相机」连接设置页并给明确文案。
- 点击 chip → `_controller.isBusy` 时忽略重复点击，否则 `reconnectLastCamera()`。
- 连接阶段文案经壳级唯一 `Scaffold` 可见（D40 已验证路径）；无记住 SSID / 权限被拒时跳「相机」页并给明确文案，不静默失败。
- **Android 12+ `WifiNetworkSpecifier` 换 Wi-Fi 仍会弹系统确认框，无法完全静默**；D40 关框快速失败继续生效。

### 4.5 步骤 5 · 文案、测试与文档

- `app/lib/l10n/tables.dart` 补 `相机`、`未连接`、`连接中…`、`进入取景`、`相机连接设置` 等短标签英文映射（`50ni` 不译）。
- `app/test/widget_test.dart` 更新 D39 断言（4 目的地、`50ni` 左上、状态灯 key 存在、红灯「未连接」），新增「点击状态灯触发连接」「绿灯 + 名称显示」「长 SSID 不溢出」「切栏不重置」；`connection_controller_test.dart` 补「点一次连上次相机」用例。
- 文档：本文件 + `devdocs/README.md` 索引 + `design/03` 留痕 + `PROGRESS.md` §4/§7。

## 5. 离线验证矩阵

| 命令 | 期望 |
|---|---|
| `flutter analyze`（app + camera_platform） | 零问题 |
| `flutter test`（app / camera_platform / protocol / replay / device） | 全绿；新增状态灯、4 目的地、`probeCamera` 复用用例 |
| `flutter build apk --debug` + `adb install -r` | 构建与装机成功、启动无崩溃（不声称真机验收通过） |

## 6. 风险与取舍

- **不改 `phonekit`**：自绘壳级顶栏复用 `context.palette`，守 AGENTS §2.2 红线；代价是顶栏样式与 `ThemedAppBar` 同步维护，但仅一处。
- **绿灯判据**：只认 PTP/握手成功，避免真机当前「已连 `DIRECT-auE1:ILCE-7C` 热点但 App 无 15740 事务」被误显示绿灯。
- **一次点按换 Wi-Fi**：`reconnectLastCamera()` 直接走 `_rememberedCameraSsid()` + `joinWifi`，复用 D37 记住 SSID 与 D40 关框快速失败机制，不做 SSDP/扫描；若相机热点改了 SSID 且系统不再记得，兜底跳「相机」连接设置页。
- **取景页独立 route**：V1 不显示状态灯；需要统一时复用 `ConnectionStatusChip`。

## 7. 待用户真机验收清单（执行后由用户回填）

1. 顶栏「50ni」在左上角，状态灯与名称紧邻其右，未连接显示红灯 + 「未连接」。
2. 底栏 4 项含相机图标的「相机」页，原连接页内容完整搬入；主页轻量落地页可进入取景与相机连接设置。
3. 连上相机热点并完成握手后，状态灯变绿，显示当前相机 Wi-Fi 名称 `DIRECT-…:ILCE-7C`（日后手工输入备注名后优先显示备注名）。
4. 点状态灯一次即切换回上次相机 Wi-Fi（系统确认框点「连接」），无需先进入「相机」页；连接中防重复点按。
5. 切「设置 / 常见问题 / 主页 / 相机」，状态灯与名称不重置；长 SSID 不换行、不挤出屏幕。
