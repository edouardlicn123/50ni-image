import 'dart:typed_data';

import 'package:camera_platform/camera_platform.dart';
import 'package:fifty_ni_image/services/guid_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protocol/protocol.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('persists, reads and clears the GUID through the platform channel',
      () async {
    String? stored;
    messenger.setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      switch (call.method) {
        case 'readGuid':
          return stored;
        case 'writeGuid':
          stored = (call.arguments as Map)['guid'] as String;
          return true;
        case 'clearGuid':
          stored = null;
          return true;
      }
      return null;
    });

    const store = CameraPlatformGuidStore();
    final guid = Uint8List.fromList(List<int>.generate(16, (i) => i + 1));
    expect(await store.read(), isNull);

    await store.write(guid);
    expect(stored, guidToHex(guid));
    expect(await store.read(), guid);

    await store.delete();
    expect(await store.read(), isNull);
  });

  test('ignores malformed values returned by storage', () async {
    messenger.setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      return 'not-a-guid';
    });
    expect(await const CameraPlatformGuidStore().read(), isNull);
  });

  test('degrades gracefully when the platform channel is missing', () async {
    // No mock handler: invokeMethod throws MissingPluginException.
    const store = CameraPlatformGuidStore();
    expect(await store.read(), isNull);
    await store.write(Uint8List(16));
    await store.delete();
  });

  test('writeGuid forwards the 32-char hex string', () async {
    Map? args;
    messenger.setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      args = call.arguments as Map?;
      return true;
    });
    final guid = Uint8List.fromList(List<int>.filled(16, 0xAB));
    expect(await CameraPlatform.writeGuid(guidToHex(guid)), isTrue);
    expect(args, <String, Object>{'guid': 'ab' * 16});
  });
}
