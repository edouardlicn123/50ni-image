import 'package:camera_platform/camera_platform.dart';
import 'package:flutter/services.dart';
import 'package:protocol/protocol.dart';

/// Persistent initiator GUID backed by Android `SharedPreferences` through
/// [CameraPlatform].
///
/// When the platform channel is unavailable (widget tests, unsupported
/// platforms) storage degrades to a no-op: reads return `null` and the
/// identity is regenerated per run without failing the connection.
class CameraPlatformGuidStore implements GuidStore {
  const CameraPlatformGuidStore();

  @override
  Future<Uint8List?> read() async {
    try {
      return parseGuidHex(await CameraPlatform.readGuid());
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> write(Uint8List guid) async {
    try {
      await CameraPlatform.writeGuid(guidToHex(guid));
    } on MissingPluginException {
      // No platform storage in tests: identity stays in memory for this run.
    } on PlatformException {
      // Storage unavailable; keep going with the generated GUID.
    }
  }

  @override
  Future<void> delete() async {
    try {
      await CameraPlatform.clearGuid();
    } on MissingPluginException {
      // Nothing to clear.
    } on PlatformException {
      // Nothing to clear.
    }
  }
}
