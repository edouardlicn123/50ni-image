import 'dart:async';

import 'package:camera_platform/camera_platform.dart';
import 'package:fifty_ni_image/data/connection_controller.dart';
import 'package:fifty_ni_image/data/network_bridge.dart';
import 'package:fifty_ni_image/services/camera_discovery.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protocol/protocol.dart';

void main() {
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
  });
}

class _FakeBridge implements NetworkBridge {
  _FakeBridge({
    this.permission = true,
    this.scanPermission = true,
    this.scanNetworks = const <WifiNetworkInfo>[],
    this.scanOutcome,
  });

  final bool permission;
  final bool scanPermission;
  final List<WifiNetworkInfo> scanNetworks;
  final WifiScanOutcome? scanOutcome;
  int bindCalls = 0;
  int multicastCalls = 0;
  int scanCalls = 0;
  int scanPermissionRequests = 0;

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
  Future<bool> requestCameraNetwork({
    required String ssid,
    String? password,
    int timeoutMs = 20000,
  }) async =>
      true;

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

Future<ProbeReport> _okProbe(String host, int port, GuidStore store) async =>
    ProbeReport(ok: true, logs: <String>[]);
