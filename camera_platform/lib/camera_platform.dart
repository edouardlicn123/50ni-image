import 'package:flutter/services.dart';

/// Dart facade for the Android system glue plugin.
///
/// This plugin only exposes platform capabilities (network binding,
/// `MulticastLock`, foreground service, `MediaStore`, permissions, USB MTP,
/// persistent settings). Protocol logic belongs in `packages/protocol`,
/// never here.
class CameraPlatform {
  CameraPlatform._();

  /// Method channel shared with `CameraPlatformPlugin.kt`.
  static const MethodChannel channel =
      MethodChannel('dev.fiftyni.image/camera_platform');

  /// Event channel carrying Wi-Fi availability transitions for reconnect logic.
  ///
  /// Events are maps with a `type` key: `available` / `lost` / `unavailable`.
  /// No SSID, BSSID or other identifying data is emitted.
  static const EventChannel networkEvents =
      EventChannel('dev.fiftyni.image/camera_network_events');

  /// Stream of Wi-Fi network availability transitions (M2-5 reconnect input).
  static Stream<String> get onNetworkEvent => networkEvents
      .receiveBroadcastStream()
      .map((dynamic event) => (event as Map)['type'] as String);

  /// Smoke check used by the skeleton test; later methods replace it as
  /// milestones land (see `devdocs/IMPLEMENTATION_PLAN.md`, M2/M5/M6).
  static Future<String?> platformVersion() {
    return channel.invokeMethod<String>('platformVersion');
  }

  /// Reads the persisted initiator GUID as 32 hex characters, or `null`.
  static Future<String?> readGuid() {
    return channel.invokeMethod<String>('readGuid');
  }

  /// Persists the initiator GUID (32 hex characters).
  static Future<bool> writeGuid(String guidHex) async {
    final ok = await channel.invokeMethod<bool>(
      'writeGuid',
      <String, Object>{'guid': guidHex},
    );
    return ok ?? false;
  }

  /// Removes the persisted initiator GUID.
  static Future<bool> clearGuid() async {
    final ok = await channel.invokeMethod<bool>('clearGuid');
    return ok ?? false;
  }

  /// Binds the process to the currently connected Wi-Fi network so that all
  /// `dart:io` sockets (PTP/IP command + event) stay on that link instead of
  /// falling back to cellular when the camera AP has no internet.
  ///
  /// Prefers a Wi-Fi network without `NET_CAPABILITY_INTERNET` (camera direct
  /// hotspot), falling back to any Wi-Fi network. Returns `true` on success.
  static Future<bool> bindCurrentWifiNetwork() async {
    final ok = await channel.invokeMethod<bool>('bindCurrentWifiNetwork');
    return ok ?? false;
  }

  /// Requests Android to join [ssid] (with optional WPA2 [password]) via
  /// `WifiNetworkSpecifier`, then binds the process to the granted network.
  ///
  /// Returns `true` when the network became available and was bound; `false`
  /// when the user cancelled or the request timed out / was unavailable.
  /// [timeoutMs] is bounded on the native side.
  static Future<bool> requestCameraNetwork({
    required String ssid,
    String? password,
    int timeoutMs = 20000,
  }) async {
    final ok = await channel.invokeMethod<bool>(
      'requestCameraNetwork',
      <String, Object>{
        'ssid': ssid,
        if (password != null && password.isNotEmpty) 'password': password,
        'timeoutMs': timeoutMs,
      },
    );
    return ok ?? false;
  }

  /// Unbinds the process network binding and releases any pending Wi-Fi
  /// request callback. Safe to call repeatedly.
  static Future<bool> unbindProcessNetwork() async {
    final ok = await channel.invokeMethod<bool>('unbindProcessNetwork');
    return ok ?? false;
  }

  /// Acquires a `WifiManager.MulticastLock` so SSDP M-SEARCH datagrams reach
  /// Dart's `RawDatagramSocket` while the screen is off.
  static Future<bool> acquireMulticastLock() async {
    final ok = await channel.invokeMethod<bool>('acquireMulticastLock');
    return ok ?? false;
  }

  /// Releases the `MulticastLock` acquired by [acquireMulticastLock].
  static Future<bool> releaseMulticastLock() async {
    final ok = await channel.invokeMethod<bool>('releaseMulticastLock');
    return ok ?? false;
  }

  /// Whether all runtime permissions needed for camera Wi-Fi are granted.
  /// On Android < 13 there are no additional dangerous permissions here.
  static Future<bool> hasNetworkPermissions() async {
    final ok = await channel.invokeMethod<bool>('hasNetworkPermissions');
    return ok ?? false;
  }

  /// Requests missing runtime permissions (Android 13+ `NEARBY_WIFI_DEVICES`).
  /// Returns `true` if already granted, `false` if the user denied or the
  /// request could not be completed. Throws a [PlatformException] if the
  /// Activity is unavailable or a request is already in flight.
  static Future<bool> requestNetworkPermissions() async {
    final ok = await channel.invokeMethod<bool>('requestNetworkPermissions');
    return ok ?? false;
  }

  /// Whether runtime permissions needed to scan Wi-Fi SSIDs (fine location)
  /// are granted.
  static Future<bool> hasWifiScanPermissions() async {
    final ok = await channel.invokeMethod<bool>('hasWifiScanPermissions');
    return ok ?? false;
  }

  /// Requests missing Wi-Fi scan permissions (fine location / nearby Wi-Fi).
  static Future<bool> requestWifiScanPermissions() async {
    final ok = await channel.invokeMethod<bool>('requestWifiScanPermissions');
    return ok ?? false;
  }

  /// Lists visible Wi-Fi SSIDs sorted by signal strength.
  ///
  /// Expected failures (permission denied, location services off, Wi-Fi off)
  /// are returned in [WifiScanOutcome.error] instead of throwing.
  static Future<WifiScanOutcome> scanWifiNetworks() async {
    final raw = await channel.invokeMethod<dynamic>('scanWifiNetworks');
    if (raw is! Map) {
      return const WifiScanOutcome.failed(WifiScanError.unavailable);
    }
    final list = raw['networks'];
    final networks = <WifiNetworkInfo>[];
    if (list is List) {
      for (final item in list) {
        if (item is! Map) continue;
        final ssid = item['ssid'];
        if (ssid is! String || ssid.trim().isEmpty) continue;
        final rssi = item['rssi'];
        networks.add(WifiNetworkInfo(
          ssid: ssid,
          rssi: rssi is int ? rssi : 0,
        ));
      }
    }
    final errorCode = raw['error'];
    WifiScanError? error;
    switch (errorCode) {
      case 'permission_denied':
        error = WifiScanError.permissionDenied;
        break;
      case 'location_disabled':
        error = WifiScanError.locationDisabled;
        break;
      case 'wifi_disabled':
        error = WifiScanError.wifiDisabled;
        break;
      case null:
        error = null;
        break;
      default:
        error = WifiScanError.unavailable;
    }
    return WifiScanOutcome(networks: networks, error: error);
  }
}

/// A Wi-Fi network reported by [CameraPlatform.scanWifiNetworks].
class WifiNetworkInfo {
  const WifiNetworkInfo({required this.ssid, required this.rssi});

  final String ssid;
  final int rssi;

  @override
  String toString() => 'WifiNetworkInfo($ssid, $rssi)';
}

/// Why a Wi-Fi scan could not list networks.
enum WifiScanError {
  permissionDenied,
  locationDisabled,
  wifiDisabled,
  unavailable,
}

/// Result of [CameraPlatform.scanWifiNetworks].
class WifiScanOutcome {
  const WifiScanOutcome({required this.networks, this.error});

  const WifiScanOutcome.failed(this.error)
      : networks = const <WifiNetworkInfo>[];

  final List<WifiNetworkInfo> networks;
  final WifiScanError? error;

  bool get ok => error == null;
}
