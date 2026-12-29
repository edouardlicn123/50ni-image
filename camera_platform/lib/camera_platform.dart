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
}
