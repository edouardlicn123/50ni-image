# 08 · 底部导航壳（HomeShell）

> 新建于 2027-01-01。用户指派：把连接页右上角的三横线菜单改成底部按钮；在「A 底部三按钮条」与「B 真·底部导航」两案之间选定 **B**。
> 本文件是 **App 外壳结构、页面职责与导航语义** 的规格母本；`design/06` §3 的菜单形态规格已按 D39 修订为底部导航。
> 文件名序号 `08` = `design/` 当前最大序号 07 + 1；章节编号遵循 `devdocs/README.md` §1.1 第 4 条。

## 1. 背景与决策

1. 2026-12-31 起的入口形态是连接页 AppBar 右上角 `PopupMenuButton<String>`（三横线），三项「主页 / 设置 / 常见问题」（D36 顺序），设置页与 FAQ 页由 `Navigator.push` 打开、各自带返回键。
2. 2027-01-01 用户要求「**将三横线菜单改为底部按钮**」，并给了两案：
   - **方案 A**：连接页底部固定一条三按钮条，点进去仍是新开的页面（返回键回连接页），改动集中在 1 个文件；
   - **方案 B**：全 App 一条底部导航栏（三个 Tab），**原地切换栏目**。
3. **用户选定方案 B**（决策 **D39**）。理由：入口常驻、标题随栏目变、返回键语义统一；代价是设置页与 FAQ 页要从「自带标题栏的独立页面」降级为「栏目内容」。
4. 本轮**不碰协议层与平台层**（`packages/*`、`camera_platform` 未改一个字节），只动 App 的外壳结构与导航。

## 2. 结构规格

### 2.1 壳（`app/lib/home_shell.dart`）

| # | 项 | 规格 |
|---|---|---|
| 2.1.1 | 位置 | `app/lib/home_shell.dart`（**App 层组合根**，与 `app.dart` 同级）。只有它同时认识 `features/connect`、`features/settings`、`features/faq`，features 之间仍不互相依赖（`AGENTS.md` §2.2） |
| 2.1.2 | 单一 Scaffold | 壳持有**全 App 唯一的 `Scaffold`**：`appBar`（标题随栏目变）+ `body`（`IndexedStack`）+ `bottomNavigationBar`（`NavigationBar`） |
| 2.1.3 | 标题 | 按栏目：`连接相机` / `设置` / `常见问题`，走 `tr()`（英文映射已存在） |
| 2.1.4 | 底栏 | Flutter 内置 `NavigationBar`（Material 3）；三目的地顺序 **主页 / 设置 / 常见问题**（沿用 D36 顺序）；图标 `home_outlined→home`、`settings_outlined→settings`、`help_outline→help` |
| 2.1.5 | 配色 | `NavigationBarTheme`：`backgroundColor = colorScheme.surface`（白）、`elevation = 0`、`surfaceTintColor = transparent`、指示器 = `primary @ 14%`；与本项目「扁平、无投影」风格一致 |
| 2.1.6 | 控制器归属 | 壳创建并持有 `ConnectionController`（未注入时自建、自行 dispose），注入给连接栏目；「忘记相机密码」回调也由壳实现（`cameraSsid` → `forgetWifiPassword`） |

### 2.2 栏目职责

| # | 栏目 | 内容 | 文件 |
|---|---|---|---|
| 2.2.1 | 主页 | 连接界面：收起态状态条 / 展开后的三圆角矩形 + 热点列表 + 长条「连接」键 | `features/connect/connect_page.dart` |
| 2.2.2 | 设置 | 「忘记相机密码」+「主题设置」 | `features/settings/settings_page.dart` |
| 2.2.3 | 常见问题 | 折叠式教程（母本见 `design/06` §4） | `features/faq/faq_page.dart` |

三个页面**都不再自带 `Scaffold` / `ThemedAppBar`**，只返回内容（`ListView`）；标题与底栏由壳提供。

### 2.3 导航语义

1. **栏目切换**：点底栏 → 原地切换，`IndexedStack` 保住已建栏目的状态；连接栏目**始终常驻**（切走再回来不会重跑 `prepare`/`discover`）。
2. **取景页仍是独立 route**：`Navigator.push` 的 `LiveViewPage` 覆盖整个窗口，**底栏不出现**（拍摄时全屏无干扰）。
3. **返回键**：壳是 `MaterialApp.home`，按返回键在栏目间**不退出**（系统默认行为：root route 的返回键直接退出 App）。从取景页按返回仍回到连接栏目。
4. **Tab 选中态不持久化**：进程被杀后重启回到「主页」——刻意为之（连接状态本来就要重跑探测）。

### 2.4 为什么三个页面都去掉了自己的 Scaffold

`ScaffoldMessenger.showSnackBar` 会把 snack bar 投给**最后一个注册**的 `Scaffold`。若三个栏目各自带 `Scaffold`（`IndexedStack` 会同时建出三个），连接页弹的提示会落到**不可见**的 FAQ 栏目里，用户什么都看不到。改成壳内唯一 `Scaffold` 后，snack bar 永远落在当前可见的壳上。

### 2.5 惰性构建

`IndexedStack` 固定三个子位（索引不能变）：连接栏目常驻；设置/FAQ 在**首次打开前**不建（占位 `SizedBox.shrink()`）。原因：①静态内容不必启动即建；②避免「隐藏栏目里的内容其实已在树里」造成的认知与测试混乱。

## 3. 改动清单

| # | 文件 | 改动 |
|---|---|---|
| 3.1 | `app/lib/home_shell.dart`（新增） | `HomeShell`：单一 Scaffold + `ThemedAppBar`（标题随栏目）+ `IndexedStack` + `NavigationBar`（三目的地）+ 控制器归属 + 「忘记相机密码」回调 |
| 3.2 | `app/lib/app.dart` | `home` 由 `ConnectPage` 改为 `HomeShell(probeOnStart: …)` |
| 3.3 | `app/lib/features/connect/connect_page.dart` | 去掉 `Scaffold`/`ThemedAppBar`/三横线菜单/`_onMenuSelected`/`_forgetCameraPassword`，改为返回 `ListView` 内容；不再 import faq/settings |
| 3.4 | `app/lib/features/settings/settings_page.dart` | 去掉 `Scaffold`/`ThemedAppBar`，改为返回 `ListView` 内容 |
| 3.5 | `app/lib/features/faq/faq_page.dart` | 同上 |
| 3.6 | `app/test/widget_test.dart` | 4 个菜单用例改用底栏目的地；连接类用例改用 `Scaffold(body: ConnectPage(…))`；新增「底栏三目的地 / 无三横线」断言 |
| 3.7 | `devdocs/design/05-connection-experience-redesign.md` | §6.1 第 1 条、§7.6、§8.2.6、§9.5 按 D39 修订 |
| 3.8 | `devdocs/design/06-faq-and-wifi-stability-guide.md` | §3.1/§3.2/§3.3、§5、§6 按 D39 修订 |
| 3.9 | `devdocs/PROGRESS.md` | §4 加 D39、§3 更新 B8、§7 追加流水 |
| 3.10 | `devdocs/HANDOFF.md`、`devdocs/README.md`、`devdocs/design/03-external-reference-notes.md` | 现状一句话、目录索引、参考项目检索留痕 |

## 4. 测试与验收

### 4.1 离线（已跑，全绿）

1. `flutter analyze`（app / camera_platform）：无问题；
2. `flutter test`（app）：**72/72**；`camera_platform` 16/16；`protocol` 142/142；`protocol_replay` 9/9；`device` 5/5。

### 4.2 真机（待用户）

| # | 场景 | 期望 |
|---|---|---|
| 4.2.1 | 启动 App | 底部三栏「主页 / 设置 / 常见问题」可见；右上角**不再有**三横线 |
| 4.2.2 | 点「设置」 | 原地切到设置栏目，标题变「设置」，选中态在第二栏；「忘记相机密码」静默生效 |
| 4.2.3 | 点「常见问题」 | 原地切到 FAQ 栏目，答案默认折叠，点开才展开 |
| 4.2.4 | 点「主页」 | 回到连接栏目，连接状态**不重置**（不重新扫描） |
| 4.2.5 | 进入取景 | 取景页全屏，**底栏不出现**；返回后回到连接栏目 |

> AI 不声称真机通过；以上 5 条由用户执行并回填结论。

## 5. 风险与待办

| # | 风险 / 待办 | 说明 |
|---|---|---|
| 5.1 | 底栏占用约 80 dp 竖向空间 | 连接栏目展开区变长，但内容在 `ListView` 里可滚动，不影响可用性 |
| 5.2 | 键盘弹出时底栏被顶起 | `Scaffold` 默认行为；指定 Wi-Fi 密码框弹出时属预期 |
| 5.3 | 长正文仍只有中文 | `design/06` §6.3 的待办未因本轮改变 |
| 5.4 | 系统返回键在栏目间不退出 App | 若日后要求「再按一次退出」，需 `PopScope` 另行设计，本轮不做 |
| 5.5 | 未来加第 4 个栏目 | 底栏上限 5 个目的地，M5 卡内浏览接入时再评估 |
