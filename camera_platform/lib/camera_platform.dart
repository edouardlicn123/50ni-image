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
}
