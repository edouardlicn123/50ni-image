import 'package:camera_platform/camera_platform.dart';
import 'package:flutter/services.dart';

/// Persistent store for camera hotspot passwords, keyed by SSID.
///
/// `null` means no password has been remembered; an empty string means an open
/// network was explicitly remembered so the app will not ask again.
abstract class WifiPasswordStore {
  Future<String?> read(String ssid);
  Future<void> save(String ssid, String password);
  Future<void> clear(String ssid);
}

/// Optional capability of a [WifiPasswordStore]: forgetting the password also
/// removes the abandoned legacy keys (`suggestion_ssid` /
/// `suggestion_password`).
///
/// The base interface stays unchanged; stores that know about the legacy keys
/// implement this extra action so a stale password cannot be migrated back on
/// the next launch.
abstract class LegacyKeyAwareWifiPasswordStore implements WifiPasswordStore {
  Future<void> clearIncludingLegacy(String ssid);
}

/// [WifiPasswordStore] backed by Android `SharedPreferences` through
/// [CameraPlatform]. Degrades to an in-memory no-op when the platform channel
/// is unavailable (widget tests, unsupported platforms).
class CameraPlatformWifiPasswordStore
    implements WifiPasswordStore, LegacyKeyAwareWifiPasswordStore {
  const CameraPlatformWifiPasswordStore();

  @override
  Future<String?> read(String ssid) async {
    try {
      return await CameraPlatform.readWifiPassword(ssid);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> save(String ssid, String password) async {
    try {
      await CameraPlatform.saveWifiPassword(ssid, password);
    } on MissingPluginException {
      // No platform storage available.
    } on PlatformException {
      // Storage unavailable; continue without persisting.
    }
  }

  @override
  Future<void> clear(String ssid) async {
    try {
      await CameraPlatform.clearWifiPassword(ssid);
    } on MissingPluginException {
      // Nothing to clear.
    } on PlatformException {
      // Nothing to clear.
    }
  }

  @override
  Future<void> clearIncludingLegacy(String ssid) async {
    try {
      await CameraPlatform.clearWifiPasswordIncludingLegacy(ssid);
    } on MissingPluginException {
      // Nothing to clear.
    } on PlatformException {
      // Nothing to clear.
    }
  }
}
