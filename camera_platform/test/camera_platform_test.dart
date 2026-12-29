import 'package:camera_platform/camera_platform.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('platformVersion forwards to the native channel', () async {
    String? receivedMethod;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      receivedMethod = call.method;
      return 'Android 15';
    });

    expect(await CameraPlatform.platformVersion(), 'Android 15');
    expect(receivedMethod, 'platformVersion');

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('GUID storage methods forward to the native channel', () async {
    final calls = <MethodCall>[];
    String? stored;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      calls.add(call);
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

    expect(await CameraPlatform.readGuid(), isNull);
    expect(await CameraPlatform.writeGuid('ab' * 16), isTrue);
    expect(stored, 'ab' * 16);
    expect(await CameraPlatform.readGuid(), 'ab' * 16);
    expect(await CameraPlatform.clearGuid(), isTrue);
    expect(await CameraPlatform.readGuid(), isNull);
    expect(
      calls.map((c) => c.method),
      <String>['readGuid', 'writeGuid', 'readGuid', 'clearGuid', 'readGuid'],
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });
}
