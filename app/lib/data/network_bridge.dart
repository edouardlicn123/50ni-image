import 'package:camera_platform/camera_platform.dart';

/// Abstraction over Android network/permission capabilities required by M2.
///
/// Injecting this lets [ConnectionController] and its tests run without a
/// platform channel or real Wi-Fi hardware.
abstract class NetworkBridge {
  Future<bool> hasNetworkPermissions();
  Future<bool> requestNetworkPermissions();
  Future<bool> bindCurrentWifiNetwork();
  Future<bool> requestCameraNetwork({
    required String ssid,
    String? password,
    int timeoutMs = 20000,
  });
  Future<bool> unbindProcessNetwork();
  Future<bool> acquireMulticastLock();
  Future<bool> releaseMulticastLock();

  /// Whether permissions needed to scan visible Wi-Fi SSIDs are granted.
  Future<bool> hasWifiScanPermissions();

  /// Requests missing Wi-Fi scan permissions (location).
  Future<bool> requestWifiScanPermissions();

  /// Scans visible Wi-Fi networks; expected failures are reported in
  /// [WifiScanOutcome.error] rather than thrown.
  Future<WifiScanOutcome> scanWifiNetworks();

  Stream<String> get onNetworkEvent;
}

/// Default [NetworkBridge] backed by the `camera_platform` plugin.
class CameraPlatformBridge implements NetworkBridge {
  const CameraPlatformBridge();

  @override
  Future<bool> hasNetworkPermissions() =>
      CameraPlatform.hasNetworkPermissions();

  @override
  Future<bool> requestNetworkPermissions() =>
      CameraPlatform.requestNetworkPermissions();

  @override
  Future<bool> bindCurrentWifiNetwork() =>
      CameraPlatform.bindCurrentWifiNetwork();

  @override
  Future<bool> requestCameraNetwork({
    required String ssid,
    String? password,
    int timeoutMs = 20000,
  }) =>
      CameraPlatform.requestCameraNetwork(
        ssid: ssid,
        password: password,
        timeoutMs: timeoutMs,
      );

  @override
  Future<bool> unbindProcessNetwork() => CameraPlatform.unbindProcessNetwork();

  @override
  Future<bool> acquireMulticastLock() => CameraPlatform.acquireMulticastLock();

  @override
  Future<bool> releaseMulticastLock() => CameraPlatform.releaseMulticastLock();

  @override
  Future<bool> hasWifiScanPermissions() =>
      CameraPlatform.hasWifiScanPermissions();

  @override
  Future<bool> requestWifiScanPermissions() =>
      CameraPlatform.requestWifiScanPermissions();

  @override
  Future<WifiScanOutcome> scanWifiNetworks() =>
      CameraPlatform.scanWifiNetworks();

  @override
  Stream<String> get onNetworkEvent => CameraPlatform.onNetworkEvent;
}
