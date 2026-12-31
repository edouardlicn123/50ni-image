import 'package:camera_platform/camera_platform.dart';
import 'package:fifty_ni_image/app.dart';
import 'package:fifty_ni_image/data/connection_controller.dart';
import 'package:fifty_ni_image/features/connect/connect_page.dart';
import 'package:fifty_ni_image/home_shell.dart';
import 'package:fifty_ni_image/data/network_bridge.dart';
import 'package:fifty_ni_image/l10n/tables.dart';
import 'package:fifty_ni_image/services/camera_discovery.dart';
import 'package:fifty_ni_image/services/wifi_password_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phonekit/phonekit.dart';
import 'package:protocol/protocol.dart';

void main() {
  testWidgets('connect page starts collapsed and reveals the operation area',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    await tester.pumpWidget(const FiftyNiApp(probeOnStart: false));

    // 顶栏 50ni 在左上，状态灯红灯 + 未连接。
    expect(find.byKey(const ValueKey<String>('brand-title')), findsOneWidget);
    expect(find.text('50ni'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('connection-indicator')),
        findsOneWidget);
    expect(find.text('未连接'), findsOneWidget);

    // 底部四个目的地；主页承担轻量概览，「相机」承载连接设置页。
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.text('主页'), findsOneWidget);
    expect(find.text('相机'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('常见问题'), findsOneWidget);

    await tester.tap(find.text('相机'));
    await tester.pumpAndSettle();

    // 相机连接设置页收起态：只有状态按键条。
    expect(find.text('尚未探测'), findsOneWidget);
    expect(find.text('展开'), findsOneWidget);

    expect(find.text('探测相机'), findsNothing);
    expect(find.text('指定 Wi-Fi'), findsNothing);
    expect(find.text('进入取景'), findsNothing);
    expect(find.text('检测到的相机热点'), findsNothing);
    expect(find.text('连接'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('status-toggle')));
    await tester.pumpAndSettle();

    // 展开态：上列三个圆角矩形按键 + 常显热点列表 + 长条连接键。
    expect(find.text('收起'), findsOneWidget);
    expect(find.text('探测相机'), findsOneWidget);
    expect(find.text('指定 Wi-Fi'), findsOneWidget);
    expect(find.text('进入取景'), findsOneWidget);
    expect(find.text('检测到的相机热点'), findsOneWidget);
    expect(find.text('显示所有 Wi-Fi'), findsOneWidget);
    expect(find.text('连接'), findsOneWidget);
    // 「在系统设置登记一次」整条调用链已删除。
    expect(find.text('在系统设置登记一次'), findsNothing);
  });

  testWidgets('connect page shows discovered endpoints and connects on tap',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    final controller = ConnectionController(
      bridge: _FakeBridge(),
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async => host == kDirectCameraHost,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: true),
      externalNetworkEvents: const Stream<String>.empty(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: Scaffold(body: ConnectPage(probeOnStart: false, controller: controller)),
      ),
    );
    await controller.prepare();
    await controller.discover();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('status-toggle')));
    await tester.pumpAndSettle();

    expect(find.text('$kDirectCameraHost:$kDefaultPtpPort'), findsOneWidget);
    expect(find.text('直连热点'), findsOneWidget);
    await tester.tap(find.text('$kDirectCameraHost:$kDefaultPtpPort'));
    await tester.pumpAndSettle();

    expect(controller.phase, ConnectionPhase.connected);
    expect(find.text('握手成功'), findsOneWidget);
  });

  testWidgets('one-tap probe asks for the password of the only camera hotspot',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    final controller = ConnectionController(
      bridge: _FakeBridge(
        scanNetworks: const <WifiNetworkInfo>[
          WifiNetworkInfo(ssid: 'JH5', rssi: -40),
          WifiNetworkInfo(ssid: 'DIRECT-auE1:ILCE-7C', rssi: -62),
        ],
      ),
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async => false,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: true),
      passwordStore: _FakePasswordStore(),
      externalNetworkEvents: const Stream<String>.empty(),
      linkReadyDelay: const Duration(milliseconds: 1),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: Scaffold(body: ConnectPage(probeOnStart: false, controller: controller)),
      ),
    );
    await tester.tap(find.byKey(const ValueKey<String>('status-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('探测相机'));
    await tester.pumpAndSettle();

    // 唯一的相机热点 → 直接要求密码（非相机热点不显示）。
    expect(find.text('JH5'), findsNothing);
    expect(find.text('连接相机 Wi-Fi'), findsOneWidget);
    expect(find.text('密码（可选）'), findsOneWidget);
  });

  testWidgets('several camera hotspots are listed instead of guessed',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    final controller = ConnectionController(
      bridge: _FakeBridge(
        scanNetworks: const <WifiNetworkInfo>[
          WifiNetworkInfo(ssid: 'DIRECT-auE1:ILCE-7C', rssi: -62),
          WifiNetworkInfo(ssid: 'DIRECT-ab12:ILCE-7M4', rssi: -70),
        ],
      ),
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async => false,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: true),
      passwordStore: _FakePasswordStore(),
      externalNetworkEvents: const Stream<String>.empty(),
      linkReadyDelay: const Duration(milliseconds: 1),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: Scaffold(body: ConnectPage(probeOnStart: false, controller: controller)),
      ),
    );
    await tester.tap(find.byKey(const ValueKey<String>('status-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('探测相机'));
    await tester.pumpAndSettle();

    // 多个相机热点 → 列出供选，不自动连接、不弹密码框。
    expect(find.text('DIRECT-auE1:ILCE-7C'), findsOneWidget);
    expect(find.text('DIRECT-ab12:ILCE-7M4'), findsOneWidget);
    expect(find.text('连接相机 Wi-Fi'), findsNothing);
  });

  testWidgets('one-tap probe joins the only camera hotspot and handshakes',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    const ssid = 'DIRECT-auE1:ILCE-7C';
    final bridge = _FakeBridge(
      scanNetworks: const <WifiNetworkInfo>[
        WifiNetworkInfo(ssid: ssid, rssi: -62),
      ],
    );
    final passwords = _FakePasswordStore()
      ..values[ssid] = 'saved-secret';
    // 相机只有在加入热点之后才可达（真实链路就是这样）。
    final controller = ConnectionController(
      bridge: bridge,
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async =>
            bridge.joinCalls > 0 && host == kDirectCameraHost,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: true),
      passwordStore: passwords,
      externalNetworkEvents: const Stream<String>.empty(),
      linkReadyDelay: const Duration(milliseconds: 1),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: Scaffold(body: ConnectPage(probeOnStart: false, controller: controller)),
      ),
    );
    await tester.tap(find.byKey(const ValueKey<String>('status-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('探测相机'));
    await tester.pumpAndSettle();

    // 一键连接：自动加入唯一热点并完成握手。
    expect(bridge.joinCalls, 1);
    expect(bridge.joinPassword, 'saved-secret');
    expect(controller.phase, ConnectionPhase.connected);
    expect(find.text('握手成功'), findsOneWidget);
  });

  testWidgets('one-tap probe without a known password opens the password dialog',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    const ssid = 'DIRECT-auE1:ILCE-7C';
    final controller = ConnectionController(
      bridge: _FakeBridge(
        scanNetworks: const <WifiNetworkInfo>[
          WifiNetworkInfo(ssid: ssid, rssi: -62),
        ],
      ),
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async => false,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: true),
      passwordStore: _FakePasswordStore(),
      externalNetworkEvents: const Stream<String>.empty(),
      linkReadyDelay: const Duration(milliseconds: 1),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: Scaffold(body: ConnectPage(probeOnStart: false, controller: controller)),
      ),
    );
    await tester.tap(find.byKey(const ValueKey<String>('status-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('探测相机'));
    await tester.pumpAndSettle();

    expect(find.text('连接相机 Wi-Fi'), findsOneWidget);
    expect(find.text('密码（可选）'), findsOneWidget);
  });

  testWidgets('picking a hotspot marks it as selected without connecting',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    const ssid = 'DIRECT-auE1:ILCE-7C';
    final bridge = _FakeBridge(
      scanNetworks: const <WifiNetworkInfo>[
        WifiNetworkInfo(ssid: ssid, rssi: -62),
      ],
    );
    final controller = ConnectionController(
      bridge: bridge,
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async => false,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: true),
      passwordStore: _FakePasswordStore(),
      externalNetworkEvents: const Stream<String>.empty(),
      linkReadyDelay: const Duration(milliseconds: 1),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: Scaffold(body: ConnectPage(probeOnStart: false, controller: controller)),
      ),
    );
    await controller.scanWifi();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('status-toggle')));
    await tester.pumpAndSettle();

    await tester.tap(find.text(ssid));
    await tester.pumpAndSettle();

    expect(find.text('已选'), findsOneWidget);
    expect(bridge.joinCalls, 0);

    // 连接键读取已存密码并连接选中的热点。
    final passwords = controller.passwordStore;
    await passwords.save(ssid, 'saved-secret');
    await tester.tap(find.byKey(const ValueKey<String>('connect-button')));
    await tester.pumpAndSettle();

    expect(bridge.joinCalls, 1);
    expect(bridge.joinPassword, 'saved-secret');
  });

  testWidgets('the settings page forgets the camera password silently',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    const ssid = 'DIRECT-auE1:ILCE-7C';
    final passwords = _FakePasswordStore()
      ..values[ssid] = 'saved-secret';
    final controller = ConnectionController(
      bridge: _FakeBridge(),
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async => false,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: true),
      passwordStore: passwords,
      externalNetworkEvents: const Stream<String>.empty(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: HomeShell(probeOnStart: false, controller: controller),
      ),
    );
    controller.selectWifi(ssid);

    // 底栏四个目的地取代了原来的三横线菜单；「忘记相机密码」不在底栏里。
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.text('主页'), findsOneWidget);
    expect(find.text('相机'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('常见问题'), findsOneWidget);
    expect(find.text('忘记相机密码'), findsNothing);

    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );

    expect(find.text('忘记相机密码'), findsOneWidget);
    expect(find.text('主题设置'), findsOneWidget);

    await tester.tap(find.text('忘记相机密码'));
    await tester.pumpAndSettle();

    // 旧密码连同旧键一起清掉，且没有任何提示。
    expect(passwords.values[ssid], isNull);
    expect(passwords.legacyClears, contains(ssid));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the FAQ tab shows the read-only help page',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    final controller = ConnectionController(
      bridge: _FakeBridge(),
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async => false,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: true),
      passwordStore: _FakePasswordStore(),
      externalNetworkEvents: const Stream<String>.empty(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: HomeShell(probeOnStart: false, controller: controller),
      ),
    );

    await tester.tap(find.text('常见问题'));
    await tester.pumpAndSettle();

    // Shell brand + bottom label + the two questions; no controller or
    // network calls.
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      3,
    );
    expect(find.text('常见问题'), findsOneWidget);
    expect(find.text('为什么手机总会自动切回家里 Wi-Fi？'), findsOneWidget);
    expect(find.text('「要与50ni-image搭配使用的设备」是什么？'), findsOneWidget);

    // 所有答案默认折叠，点开才显示正文。
    expect(find.textContaining('机制上最有效，待实测'), findsNothing);
    expect(find.textContaining('230 毫秒'), findsNothing);
    expect(find.byType(ExpansionTile), findsNWidgets(2));

    await tester.tap(find.text('为什么手机总会自动切回家里 Wi-Fi？'));
    await tester.pumpAndSettle();
    expect(find.textContaining('机制上最有效，待实测'), findsOneWidget);
    expect(find.textContaining('230 毫秒'), findsOneWidget);
  });

  testWidgets('settings opens the shared theme picker', (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    final controller = ConnectionController(
      bridge: _FakeBridge(),
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async => false,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: true),
      passwordStore: _FakePasswordStore(),
      externalNetworkEvents: const Stream<String>.empty(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: HomeShell(probeOnStart: false, controller: controller),
      ),
    );

    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('主题设置'));
    await tester.pumpAndSettle();

    // 自绘极简选择器：复用 AppTheme.presets，避开 phonekit pickTheme 的溢出。
    expect(find.text('主题设置'), findsNWidgets(2));
    expect(find.text('工程蓝'), findsNWidgets(2)); // 当前主题副标题 + 选择器项
    expect(find.text('酒红正式'), findsOneWidget);

    addTearDown(() => ThemeController.instance.apply('blue'));
    await tester.ensureVisible(find.text('酒红正式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('酒红正式'));
    await tester.pumpAndSettle();
    expect(ThemeController.instance.themeId.value, 'gov');
  });

  testWidgets('the camera tab keeps the connection page', (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    final controller = ConnectionController(
      bridge: _FakeBridge(),
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async => false,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: true),
      passwordStore: _FakePasswordStore(),
      externalNetworkEvents: const Stream<String>.empty(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: HomeShell(probeOnStart: false, controller: controller),
      ),
    );

    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('相机'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(find.byType(ConnectPage), findsOneWidget);
  });

  testWidgets('a confirmed wrong password clears it and asks again',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    const ssid = 'DIRECT-auE1:ILCE-7C';
    final bridge = _FakeBridge(
      joinOutcome: const CameraNetworkJoinOutcome(
        ok: false,
        reason: WifiJoinFailure.authFailed,
        authError: true,
        attempts: 1,
      ),
      scanNetworks: const <WifiNetworkInfo>[
        WifiNetworkInfo(ssid: ssid, rssi: -62),
      ],
    );
    final passwords = _FakePasswordStore()
      ..values[ssid] = 'stale-secret';
    final controller = ConnectionController(
      bridge: bridge,
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async => false,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: true),
      passwordStore: passwords,
      externalNetworkEvents: const Stream<String>.empty(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: Scaffold(body: ConnectPage(probeOnStart: false, controller: controller)),
      ),
    );
    await controller.scanWifi();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('status-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ssid));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('connect-button')));
    await tester.pumpAndSettle();

    expect(passwords.values[ssid], isNull);
    expect(find.text('密码不正确：请重新输入相机屏幕上的密码'), findsOneWidget);
  });

  testWidgets('a cancelled system sheet keeps the password', (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    const ssid = 'DIRECT-auE1:ILCE-7C';
    final bridge = _FakeBridge(
      joinOutcome: const CameraNetworkJoinOutcome(
        ok: false,
        reason: WifiJoinFailure.joinFailed,
        attempts: 1,
      ),
      scanNetworks: const <WifiNetworkInfo>[
        WifiNetworkInfo(ssid: ssid, rssi: -62),
      ],
    );
    final passwords = _FakePasswordStore()
      ..values[ssid] = 'saved-secret';
    final controller = ConnectionController(
      bridge: bridge,
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async => false,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: true),
      passwordStore: passwords,
      externalNetworkEvents: const Stream<String>.empty(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: Scaffold(body: ConnectPage(probeOnStart: false, controller: controller)),
      ),
    );
    await controller.scanWifi();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('status-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ssid));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('connect-button')));
    await tester.pumpAndSettle();

    // 密码保留，不弹重输框，只提示去点系统确认框。
    expect(passwords.values[ssid], 'saved-secret');
    expect(find.text('连接相机 Wi-Fi'), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('弹出的系统确认框'), findsWidgets);
  });

  testWidgets('status lamp switches red to green and tapping it rejoins last camera',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    const ssid = 'DIRECT-auE1:ILCE-7C';
    final bridge = _FakeBridge(rememberedSsids: const <String>[ssid]);
    final passwords = _FakePasswordStore()
      ..values[ssid] = 'saved-secret';
    final controller = ConnectionController(
      bridge: bridge,
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async => true,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: true),
      passwordStore: passwords,
      externalNetworkEvents: const Stream<String>.empty(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: HomeShell(probeOnStart: false, controller: controller),
      ),
    );

    // 未连接：红灯 + 未连接。
    expect(find.text('未连接'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('connection-indicator')),
        findsOneWidget);

    // 点一下状态灯：直接换到记住的相机 Wi-Fi，并完成握手。
    await tester.tap(find.byKey(const ValueKey<String>('connection-indicator')));
    await tester.pumpAndSettle();

    expect(bridge.joinCalls, 1);
    expect(bridge.joinPassword, 'saved-secret');
    expect(controller.isCameraConnected, isTrue);
    expect(find.text(ssid), findsOneWidget);
    expect(find.text('未连接'), findsNothing);

    // 切栏后状态灯保持绿灯与名称，且不重建控制器。
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text(ssid), findsOneWidget);
    await tester.tap(find.text('主页'));
    await tester.pumpAndSettle();
    expect(find.text(ssid), findsOneWidget);
  });

  testWidgets('home overview opens camera connection settings', (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    final controller = ConnectionController(
      bridge: _FakeBridge(),
      discovery: CameraDiscovery(
        prober: (host, port, timeout) async => false,
        ssdp: (_) async => <String>[],
      ),
      probeRunner: (host, port, store) async =>
          _fakeReport(host, port, ok: false),
      passwordStore: _FakePasswordStore(),
      externalNetworkEvents: const Stream<String>.empty(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: HomeShell(probeOnStart: false, controller: controller),
      ),
    );

    expect(find.text('相机连接状态'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('open-camera-settings')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(find.byType(ConnectPage), findsOneWidget);
  });
}

class _FakePasswordStore implements WifiPasswordStore, LegacyKeyAwareWifiPasswordStore {
  final Map<String, String> values = <String, String>{};
  final List<String> legacyClears = <String>[];

  @override
  Future<String?> read(String ssid) async => values[ssid];

  @override
  Future<void> save(String ssid, String password) async {
    values[ssid] = password;
  }

  @override
  Future<void> clear(String ssid) async {
    values.remove(ssid);
  }

  @override
  Future<void> clearIncludingLegacy(String ssid) async {
    legacyClears.add(ssid);
    values.remove(ssid);
  }
}

class _FakeBridge implements NetworkBridge {
  _FakeBridge({
    this.scanNetworks = const <WifiNetworkInfo>[],
    this.joinOutcome,
    this.rememberedSsids = const <String>[],
  });

  final List<WifiNetworkInfo> scanNetworks;
  final List<String> rememberedSsids;
  bool joinWifiOk = true;
  final CameraNetworkJoinOutcome? joinOutcome;
  final String? currentSsid = null;
  int scanCalls = 0;
  int joinCalls = 0;
  String? joinPassword;
  int registerCalls = 0;
  String? registerPassword;

  @override
  Future<bool> hasNetworkPermissions() async => true;

  @override
  Future<bool> requestNetworkPermissions() async => true;

  @override
  Future<bool> bindCurrentWifiNetwork() async => true;

  @override
  Future<CameraNetworkJoinOutcome> requestCameraNetwork({
    required String ssid,
    String? password,
    int timeoutMs = 20000,
  }) async {
    joinCalls++;
    joinPassword = password;
    return joinOutcome ??
        CameraNetworkJoinOutcome(
          ok: joinWifiOk,
          reason: joinWifiOk ? WifiJoinFailure.none : WifiJoinFailure.joinFailed,
        );
  }

  @override
  Future<bool> openWifiAddNetworks({
    required String ssid,
    String? password,
  }) async {
    registerCalls++;
    registerPassword = password;
    return true;
  }

  @override
  Future<String?> currentWifiSsid() async => currentSsid;

  @override
  Future<List<String>> listRememberedSsids() async => rememberedSsids;

  @override
  Future<String?> cameraBssid() async => null;

  @override
  Future<bool> unbindProcessNetwork() async => true;

  @override
  Future<bool> acquireMulticastLock() async => true;

  @override
  Future<bool> releaseMulticastLock() async => true;

  @override
  Future<bool> hasWifiScanPermissions() async => true;

  @override
  Future<bool> requestWifiScanPermissions() async => true;

  @override
  Future<WifiScanOutcome> scanWifiNetworks() async {
    scanCalls++;
    return WifiScanOutcome(networks: scanNetworks);
  }

  @override
  Stream<String> get onNetworkEvent => const Stream<String>.empty();
}

ProbeReport _fakeReport(String host, int port, {required bool ok}) =>
    ProbeReport(
      ok: ok,
      logs: <String>['$host:$port'],
      stage: ok ? null : 'InitCommandRequest',
    );
