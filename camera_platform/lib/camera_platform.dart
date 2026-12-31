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
  /// Events are maps with a `type` key: `available` / `lost` from the Wi-Fi
  /// watcher, plus `camera_ready` / `reacquire_exhausted` from the native
  /// recovery ladder. No SSID, BSSID or other identifying data is emitted.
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

  /// Reads the remembered WPA2 password for [ssid], or `null` when none was
  /// saved. An empty string means an open network was explicitly remembered.
  static Future<String?> readWifiPassword(String ssid) {
    return channel.invokeMethod<String>(
      'readWifiPassword',
      <String, Object>{'ssid': ssid},
    );
  }

  /// Remembers the password used to join [ssid] (empty for an open network).
  static Future<bool> saveWifiPassword(String ssid, String password) async {
    final ok = await channel.invokeMethod<bool>(
      'saveWifiPassword',
      <String, Object>{'ssid': ssid, 'password': password},
    );
    return ok ?? false;
  }

  /// Forgets the remembered password for [ssid].
  static Future<bool> clearWifiPassword(String ssid) async {
    final ok = await channel.invokeMethod<bool>(
      'clearWifiPassword',
      <String, Object>{'ssid': ssid},
    );
    return ok ?? false;
  }

  /// Forgets the remembered password for [ssid] **and** the abandoned legacy
  /// keys (`suggestion_ssid` / `suggestion_password`).
  ///
  /// Used by the "忘记相机密码" action: clearing only the current key would
  /// let the next launch migrate the old password back.
  static Future<bool> clearWifiPasswordIncludingLegacy(String ssid) async {
    final ok = await channel.invokeMethod<bool>(
      'clearWifiPassword',
      <String, Object>{'ssid': ssid, 'includeLegacy': true},
    );
    return ok ?? false;
  }

  /// The SSID the phone is currently connected to, or `null` when it cannot
  /// be determined (Wi-Fi off, permission missing, unknown SSID).
  ///
  /// Used to verify that the phone still sits on the camera hotspot before a
  /// reconnect handshake.
  static Future<String?> getCurrentWifiSsid() {
    return channel.invokeMethod<String>('getCurrentWifiSsid');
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

  /// Requests Android to join [ssid] (with optional WPA2 [password]) and binds
  /// the process to the granted network.
  ///
  /// Native side first reuses an already-saved Wi-Fi config (silent), then
  /// falls back to `WifiNetworkSpecifier` which forces the switch to a
  /// no-internet camera hotspot. That path shows Android's "connect to this
  /// network?" sheet; it is the only third-party API able to leave an
  /// internet-capable Wi-Fi on Android 12, which the user accepted after the
  /// suggestion-only path proved unable to connect. [timeoutMs] is bounded on
  /// the native side.
  static Future<CameraNetworkJoinOutcome> requestCameraNetwork({
    required String ssid,
    String? password,
    int timeoutMs = 60000,
  }) async {
    final raw = await channel.invokeMethod<dynamic>(
      'requestCameraNetwork',
      <String, Object>{
        'ssid': ssid,
        if (password != null && password.isNotEmpty) 'password': password,
        'timeoutMs': timeoutMs,
      },
    );
    if (raw is Map) {
      final ok = raw['ok'] == true;
      final detail = raw['detail'] as String?;
      final reason = ok
          ? WifiJoinFailure.none
          : switch (raw['reason']) {
              'hotspot_missing' => WifiJoinFailure.hotspotMissing,
              'join_failed' => WifiJoinFailure.joinFailed,
              'auth_failed' => WifiJoinFailure.authFailed,
              _ => WifiJoinFailure.timeout,
            };
      // The native side reports the confirmed authentication failure and the
      // consecutive failure count inside the diagnostic string; newer builds
      // also send them as dedicated fields.
      final authError = (raw['authError'] as int? ??
              _detailInt(detail, 'authError') ??
              0) ==
          1;
      final attempts =
          raw['attempts'] as int? ?? _detailInt(detail, 'attempts') ?? 0;
      return CameraNetworkJoinOutcome(
        ok: ok,
        reason: reason,
        detail: detail,
        authError: authError || reason == WifiJoinFailure.authFailed,
        attempts: attempts,
      );
    }
    // Compatibility with an older native side that returned a plain bool.
    return CameraNetworkJoinOutcome(
      ok: raw == true,
      reason: raw == true ? WifiJoinFailure.none : WifiJoinFailure.timeout,
    );
  }

  /// Opens the system "add Wi-Fi network" screen once so [ssid] becomes a
  /// regular saved network.
  ///
  /// Kept for reference only: the connection UI no longer calls it.
  ///
  /// A suggestion alone cannot force Android 12 to leave an internet-capable
  /// Wi-Fi for a no-internet camera hotspot. This is a user-initiated, one-time
  /// registration (a settings screen, **not** the per-tap bottom-sheet
  /// confirmation that `WifiNetworkSpecifier` shows); later joins reuse the
  /// saved config silently. Returns whether the system UI was launched.
  static Future<bool> openWifiAddNetworks({
    required String ssid,
    String? password,
  }) async {
    final ok = await channel.invokeMethod<bool>(
      'openWifiAddNetworks',
      <String, Object>{
        'ssid': ssid,
        if (password != null && password.isNotEmpty) 'password': password,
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

  /// SSIDs whose camera password this app remembers.
  ///
  /// Used as a fallback when the scan cache is stale and does not list the
  /// camera hotspot: the system specifier finds the access point by itself, so
  /// the app must not demand a fresh scan before trying a known SSID.
  static Future<List<String>> listRememberedSsids() async {
    final raw = await channel.invokeMethod<dynamic>('listRememberedSsids');
    if (raw is! List) return const <String>[];
    return raw.whereType<String>().where((s) => s.isNotEmpty).toList();
  }

  /// BSSID of the camera access point seen during the last successful join.
  static Future<String?> cameraBssid() async {
    final raw = await channel.invokeMethod<dynamic>('cameraBssid');
    return raw is String && raw.isNotEmpty ? raw : null;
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
        final bssid = item['bssid'];
        networks.add(WifiNetworkInfo(
          ssid: ssid,
          rssi: rssi is int ? rssi : 0,
          bssid: bssid is String ? bssid : '',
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

/// Why joining the camera hotspot failed; `none` means success.
enum WifiJoinFailure {
  none,
  /// The target SSID was not in the latest scan results.
  hotspotMissing,
  /// The hotspot was visible but Android never switched to it (typically a
  /// wrong or stale password / saved network config).
  joinFailed,
  /// The supplicant confirmed an authentication failure: the password is
  /// wrong and has to be entered again.
  authFailed,
  timeout,
  /// Another join was already running.
  busy,
}

/// Reads an integer field out of the native diagnostic string.
int? _detailInt(String? detail, String key) {
  if (detail == null) return null;
  final match = RegExp('(^|\\s)$key=(-?\\d+)').firstMatch(detail);
  if (match == null) return null;
  return int.tryParse(match.group(2)!);
}

/// Result of [CameraPlatform.requestCameraNetwork].
class CameraNetworkJoinOutcome {
  const CameraNetworkJoinOutcome({
    required this.ok,
    this.reason = WifiJoinFailure.none,
    this.detail,
    this.authError = false,
    this.attempts = 0,
  });

  final bool ok;
  final WifiJoinFailure reason;

  /// Native diagnostic facts (`saved` / `suggestion` / `visible` / `current`).
  /// Honor/EMUI drops third-party `Log.d`, so these are surfaced in Dart.
  final String? detail;

  /// Whether the supplicant confirmed an authentication failure, i.e. the
  /// password is wrong and has to be entered again.
  final bool authError;

  /// Consecutive failed joins for the same SSID.
  final int attempts;
}

/// A Wi-Fi network reported by [CameraPlatform.scanWifiNetworks].
class WifiNetworkInfo {
  const WifiNetworkInfo({
    required this.ssid,
    required this.rssi,
    this.bssid = '',
  });

  final String ssid;
  final int rssi;

  /// BSSID of the access point, when the platform reported it.
  ///
  /// The camera hotspot name may change (`DIRECT-<random>:<model>`) while the
  /// BSSID stays the same, so it is a second identity for the camera.
  final String bssid;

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
