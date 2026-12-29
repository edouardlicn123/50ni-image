import 'dart:async';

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
  });
}

class _FakeBridge implements NetworkBridge {
  _FakeBridge({this.permission = true});

  final bool permission;
  int bindCalls = 0;
  int multicastCalls = 0;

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
  Stream<String> get onNetworkEvent => const Stream<String>.empty();
}

CameraDiscovery get _emptyDiscovery => CameraDiscovery(
      prober: (host, port, timeout) async => false,
      ssdp: (_) async => <String>[],
    );

Future<ProbeReport> _okProbe(String host, int port, GuidStore store) async =>
    ProbeReport(ok: true, logs: <String>[]);
