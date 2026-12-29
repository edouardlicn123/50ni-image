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

  test('network binding methods forward to the native channel', () async {
    final calls = <MethodCall>[];
    bool bound = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'bindCurrentWifiNetwork':
          bound = true;
          return bound;
        case 'requestCameraNetwork':
          return bound;
        case 'unbindProcessNetwork':
          bound = false;
          return true;
        case 'acquireMulticastLock':
        case 'releaseMulticastLock':
          return true;
      }
      return null;
    });

    expect(await CameraPlatform.bindCurrentWifiNetwork(), isTrue);
    expect(
      await CameraPlatform.requestCameraNetwork(
        ssid: 'DIRECT-xx:ILCE-7C',
        password: 'secret',
        timeoutMs: 15000,
      ),
      isTrue,
    );
    expect(await CameraPlatform.acquireMulticastLock(), isTrue);
    expect(await CameraPlatform.releaseMulticastLock(), isTrue);
    expect(await CameraPlatform.unbindProcessNetwork(), isTrue);

    expect(
      calls.map((c) => c.method),
      <String>[
        'bindCurrentWifiNetwork',
        'requestCameraNetwork',
        'acquireMulticastLock',
        'releaseMulticastLock',
        'unbindProcessNetwork',
      ],
    );
    final args = calls[1].arguments as Map<Object?, Object?>;
    expect(args['ssid'], 'DIRECT-xx:ILCE-7C');
    expect(args['password'], 'secret');
    expect(args['timeoutMs'], 15000);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('requestCameraNetwork omits empty password and maps null to false',
      () async {
    MethodCall? last;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      last = call;
      return null;
    });

    expect(
      await CameraPlatform.requestCameraNetwork(ssid: 'DIRECT-xx:ILCE-7C'),
      isFalse,
    );
    expect(last!.method, 'requestCameraNetwork');
    final args = last!.arguments as Map<Object?, Object?>;
    expect(args.containsKey('password'), isFalse);
    expect(args['timeoutMs'], 20000);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('permission methods forward to the native channel', () async {
    final calls = <MethodCall>[];
    bool granted = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      calls.add(call);
      if (call.method == 'requestNetworkPermissions') granted = true;
      return call.method == 'hasNetworkPermissions' ? granted : granted;
    });

    expect(await CameraPlatform.hasNetworkPermissions(), isFalse);
    expect(await CameraPlatform.requestNetworkPermissions(), isTrue);
    expect(await CameraPlatform.hasNetworkPermissions(), isTrue);
    expect(
      calls.map((c) => c.method),
      <String>[
        'hasNetworkPermissions',
        'requestNetworkPermissions',
        'hasNetworkPermissions',
      ],
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('onNetworkEvent exposes event types without identifiers', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(CameraPlatform.networkEvents, _FakeStreamHandler());

    final events = <String>[];
    final sub = CameraPlatform.onNetworkEvent.listen(events.add);
    await Future<void>.delayed(Duration.zero);
    expect(events, <String>['available', 'lost']);
    await sub.cancel();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(CameraPlatform.networkEvents, null);
  });
}

class _FakeStreamHandler extends MockStreamHandler {
  @override
  void onListen(Object? arguments, MockStreamHandlerEventSink events) {
    events.success(<String, Object>{'type': 'available'});
    events.success(<String, Object>{'type': 'lost'});
  }

  @override
  void onCancel(Object? arguments) {}
}
