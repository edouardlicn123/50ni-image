import 'dart:async';

import 'package:camera_platform/camera_platform.dart';
import 'package:fifty_ni_image/data/connection_controller.dart';
import 'package:fifty_ni_image/data/network_bridge.dart';
import 'package:fifty_ni_image/services/camera_discovery.dart';
import 'package:fifty_ni_image/services/wifi_password_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protocol/protocol.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ConnectionController', () {
    test('prepare binds network when permission is granted', () async {
      final bridge = _FakeBridge();
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      expect(await controller.prepare(), isTrue);
      expect(controller.permissionGranted, isTrue);
      expect(controller.networkBound, isTrue);
      expect(bridge.bindCalls, 1);
      expect(bridge.multicastCalls, 1);
      expect(controller.phase, ConnectionPhase.idle);
    });

    test('prepare fails gracefully when permission is denied', () async {
      final bridge = _FakeBridge(permission: false);
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      expect(await controller.prepare(), isFalse);
      expect(controller.phase, ConnectionPhase.failed);
      expect(controller.message, contains('权限被拒绝'));
      expect(bridge.bindCalls, 0);
    });

    test('connect reports success and failure phases', () async {
      final controller = ConnectionController(
        bridge: _FakeBridge(),
        discovery: _emptyDiscovery,
        probeRunner: (host, port, store) async => ProbeReport(
          ok: host == '10.0.0.2',
          logs: <String>['probe'],
          stage: 'InitCommandRequest',
        ),
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      final ok = await controller.connectManual('10.0.0.2', 15740);
      expect(ok.ok, isTrue);
      expect(controller.phase, ConnectionPhase.connected);
      expect(controller.selected?.address, '10.0.0.2:15740');

      final bad = await controller.connectManual('10.0.0.3', 15740);
      expect(bad.ok, isFalse);
      expect(controller.phase, ConnectionPhase.failed);
      expect(controller.message, contains('握手失败'));
    });

    test('network lost marks connected session failed', () async {
      final events = StreamController<String>();
      final controller = ConnectionController(
        bridge: _FakeBridge(),
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: events.stream,
      );
      addTearDown(controller.dispose);

      await controller.connectManual('10.0.0.2', 15740);
      expect(controller.phase, ConnectionPhase.connected);
      events.add('lost');
      await Future<void>.delayed(Duration.zero);
      expect(controller.phase, ConnectionPhase.failed);
      await events.close();
    });

    test('available event after loss reconnects with backoff', () async {
      final events = StreamController<String>();
      final bridge = _FakeBridge();
      var probes = 0;
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: (host, port, store) async {
          probes++;
          return ProbeReport(ok: true, logs: <String>[]);
        },
        externalNetworkEvents: events.stream,
        backoffBase: const Duration(milliseconds: 1),
        backoffMax: const Duration(milliseconds: 4),
      );
      addTearDown(controller.dispose);

      await controller.connectManual('10.0.0.2', 15740);
      expect(probes, 1);
      events.add('lost');
      await Future<void>.delayed(Duration.zero);
      events.add('available');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(probes, 2);
      expect(controller.phase, ConnectionPhase.connected);
      expect(bridge.bindCalls, greaterThanOrEqualTo(1));
      await events.close();
    });

    test('scanWifi keeps Sony hotspots and reports count', () async {
      final bridge = _FakeBridge(
        scanNetworks: const <WifiNetworkInfo>[
          WifiNetworkInfo(ssid: 'JH5', rssi: -40),
          WifiNetworkInfo(ssid: 'DIRECT-auE1:ILCE-7C', rssi: -62),
        ],
      );
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.scanWifi();

      expect(controller.wifiScanBusy, isFalse);
      expect(controller.visibleWifiNetworks, hasLength(2));
      expect(controller.cameraWifiNetworks.map((n) => n.ssid),
          <String>['DIRECT-auE1:ILCE-7C']);
      expect(controller.wifiScanMessage, contains('发现 1 个疑似相机热点'));
      expect(bridge.scanCalls, 1);
    });

    test('scanWifi asks for location permission and explains failure',
        () async {
      final denied = _FakeBridge(scanPermission: false);
      final controller = ConnectionController(
        bridge: denied,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.scanWifi();
      expect(controller.cameraWifiNetworks, isEmpty);
      expect(controller.wifiScanMessage, contains('定位权限'));
      expect(denied.scanCalls, 0);
      expect(denied.scanPermissionRequests, 1);

      final noLocation = _FakeBridge(
        scanOutcome:
            const WifiScanOutcome.failed(WifiScanError.locationDisabled),
      );
      final controller2 = ConnectionController(
        bridge: noLocation,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller2.dispose);

      await controller2.scanWifi();
      expect(controller2.wifiScanMessage, contains('定位服务'));
    });

    test('scanWifi reports non-Sony visible networks without error', () async {
      final bridge = _FakeBridge(
        scanNetworks: const <WifiNetworkInfo>[
          WifiNetworkInfo(ssid: 'JH5', rssi: -40),
          WifiNetworkInfo(ssid: 'DIRECT-1234:HP DeskJet', rssi: -70),
        ],
      );
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.scanWifi();
      expect(controller.cameraWifiNetworks, isEmpty);
      expect(controller.wifiScanMessage, contains('未发现索尼相机热点'));
      expect(controller.wifiScanMessage, contains('2 个 Wi-Fi'));
    });

    test('probeCamera asks for the password of the only camera hotspot',
        () async {
      final bridge = _FakeBridge(
        scanNetworks: const <WifiNetworkInfo>[
          WifiNetworkInfo(ssid: 'DIRECT-auE1:ILCE-7C', rssi: -62),
        ],
      );
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        passwordStore: _FakePasswordStore(),
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.probeCamera();

      expect(bridge.bindCalls, 1);
      expect(bridge.scanCalls, 1);
      expect(controller.cameraWifiNetworks, hasLength(1));
      // 没有记住的密码 → 不自动加入，等用户输入。
      expect(bridge.joinCalls, 0);
      expect(controller.pendingPasswordSsid, 'DIRECT-auE1:ILCE-7C');
      expect(controller.message, contains('请输入密码后连接'));
    });

    test('probeCamera joins the remembered SSID when the scan cache is stale',
        () async {
      const ssid = 'DIRECT-auE1:ILCE-7C';
      // 一次也没扫到热点：真机上扫描缓存可能十分钟没刷新（Age(sec)=613）。
      final bridge = _FakeBridge(rememberedSsids: const <String>[ssid]);
      final passwords = _FakePasswordStore()..values[ssid] = 'saved-secret';
      // 相机只有在加入热点之后才可达（真实链路就是这样）。
      final discovery = CameraDiscovery(
        prober: (host, port, timeout) async =>
            bridge.joinCalls > 0 && host == kDirectCameraHost,
        ssdp: (_) async => <String>[],
      );
      final controller = ConnectionController(
        bridge: bridge,
        discovery: discovery,
        probeRunner: _okProbe,
        passwordStore: passwords,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.probeCamera();

      // 第一次点按就应当发起连接，不必让用户再点一次。
      expect(bridge.joinCalls, 1);
      expect(bridge.joinPassword, 'saved-secret');
      expect(controller.phase, ConnectionPhase.connected);
    });

    test('scan recognises the camera by the BSSID of the last join', () async {
      final bridge = _FakeBridge(
        scanNetworks: const <WifiNetworkInfo>[
          WifiNetworkInfo(
            ssid: 'DIRECT-9f3k:ILCE-7C',
            rssi: -61,
            bssid: '76:7A:90:0C:CF:81',
          ),
          WifiNetworkInfo(ssid: 'JH5', rssi: -40),
        ],
        knownCameraBssid: '76:7a:90:0c:cf:81',
      );
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.scanWifi();

      expect(
        controller.cameraWifiNetworks.map((n) => n.ssid),
        contains('DIRECT-9f3k:ILCE-7C'),
      );
    });

    test('probeCamera joins the only camera hotspot and handshakes', () async {
      const ssid = 'DIRECT-auE1:ILCE-7C';
      final bridge = _FakeBridge(
        scanNetworks: const <WifiNetworkInfo>[
          WifiNetworkInfo(ssid: ssid, rssi: -62),
        ],
      );
      final passwords = _FakePasswordStore()
        ..values[ssid] = 'saved-secret';
      // 相机只有在加入热点之后才可达（真实链路就是这样）。
      final discovery = CameraDiscovery(
        prober: (host, port, timeout) async =>
            bridge.joinCalls > 0 && host == kDirectCameraHost,
        ssdp: (_) async => <String>[],
      );
      final controller = ConnectionController(
        bridge: bridge,
        discovery: discovery,
        probeRunner: _okProbe,
        passwordStore: passwords,
        externalNetworkEvents: const Stream<String>.empty(),
        linkReadyDelay: const Duration(milliseconds: 1),
      );
      addTearDown(controller.dispose);

      await controller.probeCamera();

      // 一键连接：加入热点 → 等待链路就绪 → 握手。
      expect(bridge.joinCalls, 1);
      expect(bridge.joinPassword, 'saved-secret');
      expect(controller.phase, ConnectionPhase.connected);
      expect(controller.endpoints, isNotEmpty);
    });

    test('probeCamera lists several camera hotspots instead of guessing',
        () async {
      final bridge = _FakeBridge(
        scanNetworks: const <WifiNetworkInfo>[
          WifiNetworkInfo(ssid: 'DIRECT-auE1:ILCE-7C', rssi: -62),
          WifiNetworkInfo(ssid: 'DIRECT-ab12:ILCE-7M4', rssi: -70),
        ],
      );
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.probeCamera();

      expect(bridge.joinCalls, 0);
      expect(controller.cameraWifiNetworks, hasLength(2));
      expect(controller.message, contains('请选择要连接的热点'));
    });

    test('probeCamera skips Wi-Fi scan when camera is already reachable',
        () async {
      final bridge = _FakeBridge(
        scanNetworks: const <WifiNetworkInfo>[
          WifiNetworkInfo(ssid: 'DIRECT-auE1:ILCE-7C', rssi: -62),
        ],
      );
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _reachableDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.probeCamera();

      expect(controller.endpoints, hasLength(1));
      expect(bridge.scanCalls, 0);
      // 链路上已经有相机 → 直接握手。
      expect(controller.phase, ConnectionPhase.connected);
    });

    test('joinWifi saves the password as soon as it is known', () async {
      final bridge = _FakeBridge(joinWifiOk: false);
      final passwords = _FakePasswordStore();
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        passwordStore: passwords,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      const ssid = 'DIRECT-auE1:ILCE-7C';
      final failed = await controller.joinWifi(ssid, password: 'wrong');
      expect(failed.ok, isFalse);
      // 输入即保存：第一次失败（没有确证密码错）时密码必须还在。
      expect(failed.authFailed, isFalse);
      expect(await controller.readWifiPassword(ssid), 'wrong');
      expect(passwords.saves, hasLength(1));

      bridge.joinWifiOk = true;
      final ok = await controller.joinWifi(ssid, password: 'correct');
      expect(ok.ok, isTrue);
      expect(await controller.readWifiPassword(ssid), 'correct');
      expect(passwords.saves, hasLength(2));

      // Open networks are remembered as an empty string, distinct from null.
      final open = await controller.joinWifi('OPEN-CAM');
      expect(open.ok, isTrue);
      expect(await controller.readWifiPassword('OPEN-CAM'), '');

      await controller.forgetWifiPassword(ssid);
      expect(await controller.readWifiPassword(ssid), isNull);
    });

    test('a confirmed authentication failure clears the password at once',
        () async {
      const ssid = 'DIRECT-auE1:ILCE-7C';
      final bridge = _FakeBridge(
        joinOutcome: const CameraNetworkJoinOutcome(
          ok: false,
          reason: WifiJoinFailure.authFailed,
          authError: true,
          attempts: 1,
        ),
      );
      final passwords = _FakePasswordStore()
        ..values[ssid] = 'stale-secret';
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        passwordStore: passwords,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      final result = await controller.joinWifi(ssid, password: 'stale-secret');

      expect(result.ok, isFalse);
      expect(result.authFailed, isTrue);
      expect(controller.lastJoinAuthFailed, isTrue);
      expect(await controller.readWifiPassword(ssid), isNull);
      expect(passwords.legacyClears, contains(ssid));
    });

    test('the second consecutive failure is treated as a wrong password',
        () async {
      const ssid = 'DIRECT-auE1:ILCE-7C';
      final bridge = _FakeBridge(joinWifiOk: false);
      final passwords = _FakePasswordStore();
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        passwordStore: passwords,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      // 第一次失败：没有确证信号 → 保留密码。
      final first = await controller.joinWifi(ssid, password: 'maybe');
      expect(first.authFailed, isFalse);
      expect(await controller.readWifiPassword(ssid), 'maybe');

      // 第二次连续失败 → 未确证密码错：保留密码，只标记需要复核。
      final second = await controller.joinWifi(ssid, password: 'maybe');
      expect(second.authFailed, isFalse);
      expect(second.passwordNeedsReview, isTrue);
      expect(second.attempts, 2);
      expect(await controller.readWifiPassword(ssid), 'maybe');
      expect(controller.lastJoinPasswordNeedsReview, isTrue);
    });

    test('a successful join resets the consecutive failure counter', () async {
      const ssid = 'DIRECT-auE1:ILCE-7C';
      final bridge = _FakeBridge(joinWifiOk: false);
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        passwordStore: _FakePasswordStore(),
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.joinWifi(ssid, password: 'a');
      bridge.joinWifiOk = true;
      await controller.joinWifi(ssid, password: 'b');
      bridge.joinWifiOk = false;

      final afterSuccess = await controller.joinWifi(ssid, password: 'c');
      expect(afterSuccess.attempts, 1);
      expect(afterSuccess.authFailed, isFalse);
    });

    test('forgetWifiPassword clears the legacy keys as well', () async {
      const ssid = 'DIRECT-auE1:ILCE-7C';
      final passwords = _FakePasswordStore()
        ..values[ssid] = 'stale-secret';
      final controller = ConnectionController(
        bridge: _FakeBridge(),
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        passwordStore: passwords,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.forgetWifiPassword(ssid);

      expect(await controller.readWifiPassword(ssid), isNull);
      expect(passwords.legacyClears, <String>[ssid]);
    });

    test('the native camera_ready event triggers a discovery and handshake',
        () async {
      final events = StreamController<String>();
      var probes = 0;
      final controller = ConnectionController(
        bridge: _FakeBridge(),
        discovery: _reachableDiscovery,
        probeRunner: (host, port, store) async {
          probes++;
          return ProbeReport(ok: true, logs: <String>[]);
        },
        externalNetworkEvents: events.stream,
        linkReadyDelay: const Duration(milliseconds: 1),
      );
      addTearDown(controller.dispose);

      // 原生侧重抢成功时没有 Dart 回调，只能靠事件补一次握手。
      events.add('camera_ready');
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(probes, greaterThanOrEqualTo(1));
      expect(controller.phase, ConnectionPhase.connected);
      await events.close();
    });

    test('the reacquire_exhausted event points to system WLAN settings',
        () async {
      final events = StreamController<String>();
      var probes = 0;
      final controller = ConnectionController(
        bridge: _FakeBridge(),
        discovery: _reachableDiscovery,
        probeRunner: (host, port, store) async {
          probes++;
          return ProbeReport(ok: true, logs: <String>[]);
        },
        externalNetworkEvents: events.stream,
      );
      addTearDown(controller.dispose);

      // 原生分级恢复用尽：只给一句可执行的话，不做无效重抢或握手。
      events.add('reacquire_exhausted');
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(controller.phase, ConnectionPhase.failed);
      expect(controller.message, contains('系统 WLAN 设置'));
      expect(probes, 0);
      await events.close();
    });

    test('a hotspot the native scan lost is not reported as missing',
        () async {
      const ssid = 'DIRECT-auE1:ILCE-7C';
      final bridge = _FakeBridge(
        joinOutcome: const CameraNetworkJoinOutcome(
          ok: false,
          reason: WifiJoinFailure.hotspotMissing,
          attempts: 1,
        ),
        scanNetworks: const <WifiNetworkInfo>[
          WifiNetworkInfo(ssid: ssid, rssi: -62),
        ],
      );
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        passwordStore: _FakePasswordStore(),
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      // 我们的扫描刚看到热点，原生扫描缓存却把它刷掉了。
      await controller.scanWifi();
      final result = await controller.joinWifi(ssid, password: 'secret');

      expect(result.reason, WifiJoinFailure.joinFailed);
      expect(controller.message, contains('系统确认框'));
    });

    test('a dismissed system sheet ends the join instead of waiting for the deadline',
        () async {
      const ssid = 'DIRECT-auE1:ILCE-7C';
      // 原生请求永不返回：模拟「系统确认框被关掉，连接根本没开始」。
      final bridge = _FakeBridge(
        currentSsid: 'home-wifi',
        joinCompleter: Completer<CameraNetworkJoinOutcome>(),
      );
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        passwordStore: _FakePasswordStore(),
        externalNetworkEvents: const Stream<String>.empty(),
        joinCancelGrace: const Duration(milliseconds: 20),
      );
      addTearDown(controller.dispose);

      final pending = controller.joinWifi(ssid, password: 'secret');
      // 系统确认框被关掉 → App 回到前台。
      controller.onAppResumed();
      final result = await pending;

      expect(result.ok, isFalse);
      expect(result.cancelled, isTrue);
      expect(controller.phase, ConnectionPhase.idle);
      expect(controller.message, contains('系统确认框'));
      // 取消不是密码错：密码必须留着。
      expect(result.authFailed, isFalse);
      expect(await controller.readWifiPassword(ssid), 'secret');
    });

    test('a confirmed sheet keeps the join running', () async {
      const ssid = 'DIRECT-auE1:ILCE-7C';
      final bridge = _FakeBridge(
        currentSsid: ssid,
        joinCompleter: Completer<CameraNetworkJoinOutcome>(),
      );
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        passwordStore: _FakePasswordStore(),
        externalNetworkEvents: const Stream<String>.empty(),
        joinCancelGrace: const Duration(milliseconds: 20),
      );
      addTearDown(controller.dispose);

      final pending = controller.joinWifi(ssid, password: 'secret');
      controller.onAppResumed();
      await Future<void>.delayed(const Duration(milliseconds: 80));

      // 用户点了「连接」：手机已在相机热点上，不许提前收场。
      expect(controller.phase, ConnectionPhase.preparing);
      bridge.joinCompleter!.complete(const CameraNetworkJoinOutcome(ok: true));
      final result = await pending;

      expect(result.ok, isTrue);
      expect(result.cancelled, isFalse);
    });

    test('a network drop clears the stale endpoints and selection', () async {
      final events = StreamController<String>();
      final controller = ConnectionController(
        bridge: _FakeBridge(),
        discovery: _reachableDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: events.stream,
      );
      addTearDown(controller.dispose);

      await controller.discover();
      expect(controller.endpoints, isNotEmpty);
      await controller.connectManual('10.0.0.2', 15740);
      expect(controller.selected, isNotNull);

      events.add('lost');
      await Future<void>.delayed(Duration.zero);

      expect(controller.endpoints, isEmpty);
      expect(controller.selected, isNull);
      await events.close();
    });

    test('returning to the foreground clears the stale endpoints', () async {
      final controller = ConnectionController(
        bridge: _FakeBridge(),
        discovery: _reachableDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.discover();
      expect(controller.endpoints, isNotEmpty);

      controller.onAppResumed();

      expect(controller.endpoints, isEmpty);
      expect(controller.selected, isNull);
    });

    test('registerWifiWithSystem forwards the one-time system registration',
        () async {
      final bridge = _FakeBridge();
      final controller = ConnectionController(
        bridge: bridge,
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      expect(
        await controller.registerWifiWithSystem(
          'DIRECT-auE1:ILCE-7C',
          password: 'fUp6T9me',
        ),
        isTrue,
      );
      expect(bridge.registerCalls, 1);
      expect(bridge.registerPassword, 'fUp6T9me');
    });

    test('probeCamera explains how to enable camera hotspot when nothing found',
        () async {
      final controller = ConnectionController(
        bridge: _FakeBridge(),
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.probeCamera();

      expect(controller.message, contains('使用智能手机控制'));
      expect(controller.wifiScanMessage, contains('未发现索尼相机热点'));
    });

    test('reconnectLastCamera joins remembered SSID without scanning', () async {
      const ssid = 'DIRECT-auE1:ILCE-7C';
      final bridge = _FakeBridge(rememberedSsids: const <String>[ssid]);
      final passwords = _FakePasswordStore()..values[ssid] = 'secret';
      final controller = ConnectionController(
        bridge: bridge,
        discovery: CameraDiscovery(
          prober: (host, port, timeout) async => true,
          ssdp: (_) async => <String>[],
        ),
        probeRunner: _okProbe,
        passwordStore: passwords,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.reconnectLastCamera();

      expect(bridge.joinCalls, 1);
      expect(bridge.joinSsid, ssid);
      expect(bridge.joinPassword, 'secret');
      expect(bridge.scanCalls, 0);
      expect(controller.phase, ConnectionPhase.connected);
      expect(controller.isCameraConnected, isTrue);
      expect(controller.connectionLabel, ssid);
    });

    test('connectionLabel prefers manual alias and reports red when disconnected',
        () async {
      final controller = ConnectionController(
        bridge: _FakeBridge(),
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      expect(controller.isCameraConnected, isFalse);
      expect(controller.connectionLabel, '未连接');

      controller.cameraDisplayName = ' 我的相机 ';
      expect(controller.connectionLabel, '未连接');

      await controller.connectManual('10.0.0.2', 15740);
      expect(controller.isCameraConnected, isTrue);
      expect(controller.connectionLabel, '我的相机');

      controller.cameraDisplayName = null;
      expect(controller.connectionLabel, '相机已连接');
    });

    test('reconnectLastCamera explains fallback when no SSID remembered',
        () async {
      final controller = ConnectionController(
        bridge: _FakeBridge(),
        discovery: _emptyDiscovery,
        probeRunner: _okProbe,
        externalNetworkEvents: const Stream<String>.empty(),
      );
      addTearDown(controller.dispose);

      await controller.reconnectLastCamera();

      expect(controller.phase, ConnectionPhase.idle);
      expect(controller.message, contains('尚未记住相机 Wi-Fi'));
    });
  });
}

class _FakePasswordStore
    implements WifiPasswordStore, LegacyKeyAwareWifiPasswordStore {
  final Map<String, String> values = <String, String>{};
  final List<(String, String)> saves = <(String, String)>[];
  final List<String> legacyClears = <String>[];

  @override
  Future<String?> read(String ssid) async => values[ssid];

  @override
  Future<void> save(String ssid, String password) async {
    values[ssid] = password;
    saves.add((ssid, password));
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
    this.permission = true,
    this.scanPermission = true,
    this.scanNetworks = const <WifiNetworkInfo>[],
    this.scanOutcome,
    this.joinWifiOk = true,
    this.joinOutcome,
    this.rememberedSsids = const <String>[],
    this.knownCameraBssid,
    this.currentSsid,
    this.joinCompleter,
  });

  final bool permission;
  final bool scanPermission;
  final List<WifiNetworkInfo> scanNetworks;
  final WifiScanOutcome? scanOutcome;
  bool joinWifiOk;
  final CameraNetworkJoinOutcome? joinOutcome;
  final List<String> rememberedSsids;
  final String? knownCameraBssid;

  /// SSID the phone currently sits on (null = unknown).
  final String? currentSsid;

  /// When set, the join never finishes on its own: the test drives it.
  final Completer<CameraNetworkJoinOutcome>? joinCompleter;
  int joinCalls = 0;
  String? joinSsid;
  String? joinPassword;
  int bindCalls = 0;
  int multicastCalls = 0;
  int scanCalls = 0;
  int scanPermissionRequests = 0;
  int registerCalls = 0;
  String? registerPassword;

  @override
  Future<bool> hasNetworkPermissions() async => permission;

  @override
  Future<bool> requestNetworkPermissions() async => permission;

  @override
  Future<bool> bindCurrentWifiNetwork() async {
    bindCalls++;
    return true;
  }

  @override
  Future<CameraNetworkJoinOutcome> requestCameraNetwork({
    required String ssid,
    String? password,
    int timeoutMs = 20000,
  }) async {
    joinCalls++;
    joinSsid = ssid;
    joinPassword = password;
    final pending = joinCompleter;
    if (pending != null) return pending.future;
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
  Future<String?> cameraBssid() async => knownCameraBssid;

  @override
  Future<bool> unbindProcessNetwork() async => true;

  @override
  Future<bool> acquireMulticastLock() async {
    multicastCalls++;
    return true;
  }

  @override
  Future<bool> releaseMulticastLock() async => true;

  @override
  Future<bool> hasWifiScanPermissions() async => scanPermission;

  @override
  Future<bool> requestWifiScanPermissions() async {
    scanPermissionRequests++;
    return scanPermission;
  }

  @override
  Future<WifiScanOutcome> scanWifiNetworks() async {
    scanCalls++;
    return scanOutcome ?? WifiScanOutcome(networks: scanNetworks);
  }

  @override
  Stream<String> get onNetworkEvent => const Stream<String>.empty();
}

CameraDiscovery get _emptyDiscovery => CameraDiscovery(
      prober: (host, port, timeout) async => false,
      ssdp: (_) async => <String>[],
    );

CameraDiscovery get _reachableDiscovery => CameraDiscovery(
      prober: (host, port, timeout) async => host == kDirectCameraHost,
      ssdp: (_) async => <String>[],
    );

Future<ProbeReport> _okProbe(String host, int port, GuidStore store) async =>
    ProbeReport(ok: true, logs: <String>[]);
