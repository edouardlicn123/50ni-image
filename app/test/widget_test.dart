import 'package:fifty_ni_image/app.dart';
import 'package:fifty_ni_image/data/connection_controller.dart';
import 'package:fifty_ni_image/features/connect/connect_page.dart';
import 'package:fifty_ni_image/data/network_bridge.dart';
import 'package:fifty_ni_image/l10n/tables.dart';
import 'package:fifty_ni_image/services/camera_discovery.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phonekit/phonekit.dart';
import 'package:protocol/protocol.dart';

void main() {
  testWidgets('connect page renders M2 controls with phonekit theme',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    // Do not hit the network from a widget test.
    await tester.pumpWidget(const FiftyNiApp(probeOnStart: false));

    expect(find.text('连接相机'), findsOneWidget);
    expect(find.text('尚未探测'), findsOneWidget);
    expect(find.text('重新探测'), findsOneWidget);
    expect(find.text('发现的相机'), findsOneWidget);
    expect(find.text('手动连接'), findsOneWidget);
    expect(find.byIcon(Icons.wifi_outlined), findsOneWidget);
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
      probeRunner: (host, port, store) async => _fakeReport(host, port, ok: true),
      externalNetworkEvents: const Stream<String>.empty(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themeData(AppTheme.byId('light')),
        home: ConnectPage(probeOnStart: false, controller: controller),
      ),
    );
    await controller.prepare();
    await controller.discover();
    await tester.pump();

    expect(find.text('$kDirectCameraHost:$kDefaultPtpPort'), findsOneWidget);
    expect(find.text('直连热点'), findsOneWidget);
    await tester.tap(find.text('$kDirectCameraHost:$kDefaultPtpPort'));
    await tester.pumpAndSettle();

    expect(controller.phase, ConnectionPhase.connected);
    expect(find.text('握手成功'), findsOneWidget);
    expect(find.text('进入取景'), findsOneWidget);
  });
}

class _FakeBridge implements NetworkBridge {
  @override
  Future<bool> hasNetworkPermissions() async => true;

  @override
  Future<bool> requestNetworkPermissions() async => true;

  @override
  Future<bool> bindCurrentWifiNetwork() async => true;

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
  Future<bool> acquireMulticastLock() async => true;

  @override
  Future<bool> releaseMulticastLock() async => true;

  @override
  Stream<String> get onNetworkEvent => const Stream<String>.empty();
}

ProbeReport _fakeReport(String host, int port, {required bool ok}) =>
    ProbeReport(
      ok: ok,
      logs: <String>['$host:$port'],
      stage: ok ? null : 'InitCommandRequest',
    );
