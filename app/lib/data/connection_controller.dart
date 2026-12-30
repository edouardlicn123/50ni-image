import 'dart:async';

import 'package:camera_platform/camera_platform.dart';
import 'package:flutter/foundation.dart';
import 'package:protocol/protocol.dart';

import '../services/camera_discovery.dart';
import '../services/guid_store.dart';
import 'network_bridge.dart';

/// High-level connection phase shown in the UI.
enum ConnectionPhase {
  idle,
  preparing,
  discovering,
  connecting,
  connected,
  failed,
}

/// Runs a handshake probe against a resolved endpoint. Injectable for tests.
typedef ProbeRunner = Future<ProbeReport> Function(
  String host,
  int port,
  GuidStore guidStore,
);

/// Default [ProbeRunner] using the protocol package's [HandshakeProbe] over
/// `SocketTransport`. Never runs the real-device diagnostic experiments.
Future<ProbeReport> socketProbeRunner(
  String host,
  int port,
  GuidStore guidStore,
) {
  return HandshakeProbe(
    openCommand: () => SocketTransport(host, port),
    openEvent: () => SocketTransport(host, port),
    friendlyName: '50ni-image',
    guidStore: guidStore,
    timeout: const Duration(seconds: 5),
    runExperiments: false,
  ).run();
}

/// Coordinates M2 connection experience: permissions, network binding,
/// discovery, handshake and (M2-5) reconnect with exponential backoff.
///
/// All side effects are injected so the state machine can be unit-tested
/// offline without a platform channel or camera hardware.
class ConnectionController extends ChangeNotifier {
  ConnectionController({
    NetworkBridge? bridge,
    CameraDiscovery? discovery,
    GuidStore? guidStore,
    ProbeRunner? probeRunner,
    Stream<String>? externalNetworkEvents,
    this.backoffBase = const Duration(seconds: 1),
    this.backoffMax = const Duration(seconds: 30),
  })  : bridge = bridge ?? const CameraPlatformBridge(),
        discovery = discovery ?? CameraDiscovery(),
        guidStore = guidStore ?? const CameraPlatformGuidStore(),
        probeRunner = probeRunner ?? socketProbeRunner,
        externalNetworkEvents = externalNetworkEvents ??
            (bridge ?? const CameraPlatformBridge()).onNetworkEvent {
    _eventSub = this.externalNetworkEvents.listen(_onNetworkEvent);
  }

  final NetworkBridge bridge;
  final CameraDiscovery discovery;
  final GuidStore guidStore;
  final ProbeRunner probeRunner;
  final Stream<String> externalNetworkEvents;
  final Duration backoffBase;
  final Duration backoffMax;

  StreamSubscription<String>? _eventSub;
  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;

  ConnectionPhase phase = ConnectionPhase.idle;
  List<DiscoveredCamera> endpoints = <DiscoveredCamera>[];
  ProbeReport? report;
  DiscoveredCamera? selected;
  String? message;
  bool permissionGranted = false;
  bool networkBound = false;

  /// Camera-like hotspots found by the last [scanWifi] (best first).
  List<WifiNetworkInfo> cameraWifiNetworks = <WifiNetworkInfo>[];

  /// All visible SSIDs from the last [scanWifi].
  List<WifiNetworkInfo> visibleWifiNetworks = <WifiNetworkInfo>[];

  /// User-facing status / failure hint from [scanWifi].
  String? wifiScanMessage;
  bool wifiScanBusy = false;

  bool get isBusy =>
      phase == ConnectionPhase.preparing ||
      phase == ConnectionPhase.discovering ||
      phase == ConnectionPhase.connecting;

  /// Step 1: check/request permissions, bind the process to the current Wi-Fi
  /// and acquire MulticastLock for SSDP. Returns false when permission is
  /// denied (caller can still fall back to manual IP).
  Future<bool> prepare() async {
    if (isBusy) return false;
    _setPhase(ConnectionPhase.preparing, message: '准备网络…');
    try {
      permissionGranted = await bridge.hasNetworkPermissions();
      if (!permissionGranted) {
        permissionGranted = await bridge.requestNetworkPermissions();
      }
      if (!permissionGranted) {
        _setPhase(ConnectionPhase.failed, message: '权限被拒绝，可手动连接相机 Wi-Fi 后重试');
        return false;
      }
      networkBound = await bridge.bindCurrentWifiNetwork();
      await bridge.acquireMulticastLock();
      _setPhase(ConnectionPhase.idle,
          message: networkBound ? '已绑定相机网络' : '未检测到 Wi-Fi，请手动连接相机热点');
      return true;
    } catch (e) {
      _setPhase(ConnectionPhase.failed, message: '网络准备失败：$e');
      return false;
    }
  }

  /// Asks Android to join [ssid] with optional WPA2 [password], then binds.
  Future<bool> joinWifi(String ssid, {String? password}) async {
    if (isBusy) return false;
    _setPhase(ConnectionPhase.preparing, message: '连接 Wi-Fi「$ssid」…');
    try {
      final ok = await bridge.requestCameraNetwork(
        ssid: ssid,
        password: password,
      );
      networkBound = ok;
      _setPhase(ConnectionPhase.idle,
          message: ok ? '已连接相机 Wi-Fi' : '未能连接 Wi-Fi，请检查密码或热点状态');
      return ok;
    } catch (e) {
      _setPhase(ConnectionPhase.failed, message: '连接 Wi-Fi 失败：$e');
      return false;
    }
  }

  /// Step 2: scan for reachable cameras on the bound link.
  Future<List<DiscoveredCamera>> discover() async {
    if (isBusy) return endpoints;
    _setPhase(ConnectionPhase.discovering, message: '发现相机…');
    try {
      endpoints = await discovery.discover();
      _setPhase(
        ConnectionPhase.idle,
        message: endpoints.isEmpty
            ? '未发现相机：请先连接相机热点，或点「检测相机 Wi-Fi」'
            : '发现 ${endpoints.length} 台相机',
      );
      return endpoints;
    } catch (e) {
      _setPhase(ConnectionPhase.failed, message: '发现失败：$e');
      return <DiscoveredCamera>[];
    }
  }

  /// Scans visible Wi-Fi SSIDs and keeps Sony-camera-like hotspots
  /// (`DIRECT-xxxx:ILCE-7C` etc.) so the user can join one with a tap.
  ///
  /// Requests location permission when needed; failures are reported in
  /// [wifiScanMessage] instead of throwing.
  Future<void> scanWifi() async {
    if (wifiScanBusy || isBusy) return;
    wifiScanBusy = true;
    wifiScanMessage = null;
    cameraWifiNetworks = <WifiNetworkInfo>[];
    visibleWifiNetworks = <WifiNetworkInfo>[];
    _notify();
    try {
      var granted = await bridge.hasWifiScanPermissions();
      if (!granted) granted = await bridge.requestWifiScanPermissions();
      if (!granted) {
        wifiScanMessage = '未授予定位权限，无法扫描 Wi-Fi：可在系统设置授权后重试，或手动连接相机热点';
        return;
      }
      final outcome = await bridge.scanWifiNetworks();
      if (!outcome.ok) {
        wifiScanMessage = switch (outcome.error!) {
          WifiScanError.permissionDenied =>
            '未授予定位权限，无法扫描 Wi-Fi：可在系统设置授权后重试，或手动连接相机热点',
          WifiScanError.locationDisabled => '系统定位服务未开启：请打开手机定位后重试扫描 Wi-Fi',
          WifiScanError.wifiDisabled => '手机 Wi-Fi 未开启',
          WifiScanError.unavailable => 'Wi-Fi 扫描不可用：请手动连接相机热点，或用下方手动 IP',
        };
        return;
      }
      visibleWifiNetworks = outcome.networks;
      cameraWifiNetworks = rankCameraWifiNetworks(outcome.networks);
      wifiScanMessage = cameraWifiNetworks.isNotEmpty
          ? '发现 ${cameraWifiNetworks.length} 个疑似相机热点'
          : '未发现索尼相机热点（可见 ${outcome.networks.length} 个 Wi-Fi）';
    } catch (e) {
      wifiScanMessage = 'Wi-Fi 扫描失败：$e';
    } finally {
      wifiScanBusy = false;
      _notify();
    }
  }

  /// Step 3: run a handshake probe against [endpoint].
  Future<ProbeReport> connect(DiscoveredCamera endpoint) async {
    _cancelReconnect();
    selected = endpoint;
    _setPhase(ConnectionPhase.connecting, message: '连接 ${endpoint.address}…');
    try {
      final result = await probeRunner(endpoint.host, endpoint.port, guidStore);
      report = result;
      _reconnectAttempt = 0;
      _setPhase(
        result.ok ? ConnectionPhase.connected : ConnectionPhase.failed,
        message: result.ok ? '握手成功' : '握手失败（${result.stage ?? '?'}）',
      );
      return result;
    } catch (e) {
      final failure = ProbeReport(ok: false, logs: <String>['探测异常：$e']);
      report = failure;
      _setPhase(ConnectionPhase.failed, message: '探测异常：$e');
      return failure;
    }
  }

  /// Convenience for a manually entered host/port.
  Future<ProbeReport> connectManual(String host, int port) {
    return connect(DiscoveredCamera(
      host: host.trim(),
      port: port,
      source: DiscoverySource.manual,
    ));
  }

  /// M2-5: a Wi-Fi `available` event triggers exponential-backoff reconnect
  /// only when a previous endpoint was selected and we are not connected.
  void _onNetworkEvent(String type) {
    if (type == 'lost') {
      if (phase == ConnectionPhase.connected ||
          phase == ConnectionPhase.connecting) {
        _setPhase(ConnectionPhase.failed, message: '相机网络已断开');
      }
      return;
    }
    if (type != 'available') return;
    if (selected == null || phase == ConnectionPhase.connected || isBusy) {
      return;
    }
    _scheduleReconnect();
  }

  /// Called when the app returns to the foreground (M2-5 lifecycle hook).
  void onAppResumed() {
    if (selected == null || phase == ConnectionPhase.connected || isBusy) {
      return;
    }
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_reconnectTimer != null) return;
    final exponent = _reconnectAttempt < 8 ? _reconnectAttempt : 8;
    final delay = Duration(
      milliseconds: (backoffBase.inMilliseconds * (1 << exponent))
          .clamp(0, backoffMax.inMilliseconds),
    );
    _reconnectAttempt++;
    _reconnectTimer = Timer(delay, () async {
      _reconnectTimer = null;
      final endpoint = selected;
      if (endpoint == null || phase == ConnectionPhase.connected || isBusy) {
        return;
      }
      await bridge.bindCurrentWifiNetwork();
      await connect(endpoint);
    });
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  void _setPhase(ConnectionPhase next, {String? message}) {
    phase = next;
    if (message != null) this.message = message;
    _notify();
  }

  void _notify() {
    if (!hasListeners) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _cancelReconnect();
    _eventSub?.cancel();
    super.dispose();
  }
}
