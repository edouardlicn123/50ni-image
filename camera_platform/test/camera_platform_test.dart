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
          return <String, Object>{
            'ok': bound,
            'reason': bound ? 'connected' : 'join_failed',
          };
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
      (await CameraPlatform.requestCameraNetwork(
        ssid: 'DIRECT-xx:ILCE-7C',
        password: 'secret',
        timeoutMs: 15000,
      ))
          .ok,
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

  test('requestCameraNetwork omits empty password and maps null to failure',
      () async {
    MethodCall? last;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      last = call;
      return null;
    });

    expect(
      (await CameraPlatform.requestCameraNetwork(ssid: 'DIRECT-xx:ILCE-7C')).ok,
      isFalse,
    );
    expect(last!.method, 'requestCameraNetwork');
    final args = last!.arguments as Map<Object?, Object?>;
    expect(args.containsKey('password'), isFalse);
    expect(args['timeoutMs'], 60000);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('requestCameraNetwork maps native failure reasons', () async {
    String nativeReason = 'hotspot_missing';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      return <String, Object>{'ok': false, 'reason': nativeReason};
    });

    expect(
      (await CameraPlatform.requestCameraNetwork(ssid: 'CAM')).reason,
      WifiJoinFailure.hotspotMissing,
    );
    nativeReason = 'join_failed';
    expect(
      (await CameraPlatform.requestCameraNetwork(ssid: 'CAM')).reason,
      WifiJoinFailure.joinFailed,
    );
    nativeReason = 'auth_failed';
    expect(
      (await CameraPlatform.requestCameraNetwork(ssid: 'CAM')).reason,
      WifiJoinFailure.authFailed,
    );
    nativeReason = 'timeout';
    expect(
      (await CameraPlatform.requestCameraNetwork(ssid: 'CAM')).reason,
      WifiJoinFailure.timeout,
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('openWifiAddNetworks forwards ssid/password and maps null to false',
      () async {
    MethodCall? last;
    bool opened = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      last = call;
      return opened;
    });

    expect(
      await CameraPlatform.openWifiAddNetworks(
        ssid: 'DIRECT-auE1:ILCE-7C',
        password: 'fUp6T9me',
      ),
      isTrue,
    );
    expect(last!.method, 'openWifiAddNetworks');
    final args = last!.arguments as Map<Object?, Object?>;
    expect(args['ssid'], 'DIRECT-auE1:ILCE-7C');
    expect(args['password'], 'fUp6T9me');

    await CameraPlatform.openWifiAddNetworks(ssid: 'OPEN');
    expect((last!.arguments as Map<Object?, Object?>).containsKey('password'),
        isFalse);

    opened = false;
    expect(await CameraPlatform.openWifiAddNetworks(ssid: 'OPEN'), isFalse);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('join outcome carries native diagnostics for ROMs that drop Log.d',
      () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      return <String, Object>{
        'ok': false,
        'reason': 'join_failed',
        'detail': 'saved=false suggestion=0 visible=true current=he',
      };
    });

    final outcome = await CameraPlatform.requestCameraNetwork(ssid: 'CAM');
    expect(outcome.reason, WifiJoinFailure.joinFailed);
    expect(outcome.detail, contains('current=he'));

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('join outcome parses the authentication failure and attempt count',
      () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      return <String, Object>{
        'ok': false,
        'reason': 'auth_failed',
        'detail': 'specifier=1 saved=false visible=true current=he '
            'authError=1 attempts=2',
      };
    });

    final outcome = await CameraPlatform.requestCameraNetwork(ssid: 'CAM');
    expect(outcome.reason, WifiJoinFailure.authFailed);
    expect(outcome.authError, isTrue);
    expect(outcome.attempts, 2);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('join outcome reads the dedicated auth fields when present', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      return <String, Object>{
        'ok': false,
        'reason': 'join_failed',
        'detail': 'specifier=1',
        'authError': 1,
        'attempts': 3,
      };
    });

    final outcome = await CameraPlatform.requestCameraNetwork(ssid: 'CAM');
    expect(outcome.reason, WifiJoinFailure.joinFailed);
    expect(outcome.authError, isTrue);
    expect(outcome.attempts, 3);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('forgetting the password can clear the legacy keys as well', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      calls.add(call);
      return true;
    });

    expect(
      await CameraPlatform.clearWifiPasswordIncludingLegacy('DIRECT-auE1:ILCE-7C'),
      isTrue,
    );
    final args = calls.single.arguments as Map<Object?, Object?>;
    expect(args['ssid'], 'DIRECT-auE1:ILCE-7C');
    expect(args['includeLegacy'], isTrue);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('current Wi-Fi SSID is forwarded to the native channel', () async {
    MethodCall? last;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      last = call;
      return 'DIRECT-auE1:ILCE-7C';
    });

    expect(
      await CameraPlatform.getCurrentWifiSsid(),
      'DIRECT-auE1:ILCE-7C',
    );
    expect(last!.method, 'getCurrentWifiSsid');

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

  test('Wi-Fi scan methods forward and parse outcomes', () async {
    final calls = <MethodCall>[];
    Map<String, Object?> response = <String, Object?>{
      'networks': <Map<String, Object>>[
        <String, Object>{'ssid': 'DIRECT-auE1:ILCE-7C', 'rssi': -58},
        <String, Object>{'ssid': 'JH5', 'rssi': -40},
      ],
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'hasWifiScanPermissions':
          return true;
        case 'requestWifiScanPermissions':
          return true;
        case 'scanWifiNetworks':
          return response;
      }
      return null;
    });

    expect(await CameraPlatform.hasWifiScanPermissions(), isTrue);
    expect(await CameraPlatform.requestWifiScanPermissions(), isTrue);
    final outcome = await CameraPlatform.scanWifiNetworks();
    expect(outcome.ok, isTrue);
    expect(outcome.networks.map((n) => n.ssid),
        <String>['DIRECT-auE1:ILCE-7C', 'JH5']);
    expect(outcome.networks.first.rssi, -58);

    response = <String, Object?>{
      'networks': <Object>[],
      'error': 'location_disabled',
    };
    final failed = await CameraPlatform.scanWifiNetworks();
    expect(failed.error, WifiScanError.locationDisabled);
    expect(failed.networks, isEmpty);
    expect(
      calls.map((c) => c.method),
      <String>[
        'hasWifiScanPermissions',
        'requestWifiScanPermissions',
        'scanWifiNetworks',
        'scanWifiNetworks',
      ],
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('scan results carry the BSSID and remembered SSIDs are listed',
      () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'scanWifiNetworks':
          return <String, Object?>{
            'networks': <Map<String, Object>>[
              <String, Object>{
                'ssid': 'DIRECT-auE1:ILCE-7C',
                'rssi': -58,
                'bssid': '76:7A:90:0C:CF:81',
              },
            ],
          };
        case 'listRememberedSsids':
          return <String>['DIRECT-auE1:ILCE-7C'];
        case 'cameraBssid':
          return '76:7A:90:0C:CF:81';
      }
      return null;
    });

    final outcome = await CameraPlatform.scanWifiNetworks();
    expect(outcome.networks.first.bssid, '76:7A:90:0C:CF:81');
    expect(await CameraPlatform.listRememberedSsids(),
        <String>['DIRECT-auE1:ILCE-7C']);
    expect(await CameraPlatform.cameraBssid(), '76:7A:90:0C:CF:81');
    expect(
      calls.map((c) => c.method),
      <String>['scanWifiNetworks', 'listRememberedSsids', 'cameraBssid'],
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('Wi-Fi password storage methods forward to the native channel',
      () async {
    final calls = <MethodCall>[];
    final saved = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, (call) async {
      calls.add(call);
      final args = call.arguments as Map;
      final ssid = args['ssid'] as String;
      switch (call.method) {
        case 'readWifiPassword':
          return saved[ssid];
        case 'saveWifiPassword':
          saved[ssid] = args['password'] as String;
          return true;
        case 'clearWifiPassword':
          saved.remove(ssid);
          return true;
      }
      return null;
    });

    const ssid = 'DIRECT-auE1:ILCE-7C';
    expect(await CameraPlatform.readWifiPassword(ssid), isNull);
    expect(await CameraPlatform.saveWifiPassword(ssid, 'secret'), isTrue);
    expect(await CameraPlatform.readWifiPassword(ssid), 'secret');
    expect(await CameraPlatform.saveWifiPassword('OPEN-AP', ''), isTrue);
    expect(await CameraPlatform.readWifiPassword('OPEN-AP'), '');
    expect(await CameraPlatform.clearWifiPassword(ssid), isTrue);
    expect(await CameraPlatform.readWifiPassword(ssid), isNull);
    expect(
      calls.map((c) => c.method),
      <String>[
        'readWifiPassword',
        'saveWifiPassword',
        'readWifiPassword',
        'saveWifiPassword',
        'readWifiPassword',
        'clearWifiPassword',
        'readWifiPassword',
      ],
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CameraPlatform.channel, null);
  });

  test('onNetworkEvent exposes event types without identifiers', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
            CameraPlatform.networkEvents, _FakeStreamHandler());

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
