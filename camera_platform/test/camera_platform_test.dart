import 'package:camera_platform/camera_platform.dart';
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
}
