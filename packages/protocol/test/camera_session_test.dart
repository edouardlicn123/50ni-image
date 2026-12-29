import 'dart:async';
import 'dart:typed_data';

import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

import 'support/fake_camera.dart';

void main() {
  group('CameraSession', () {
    test('connects through handshake + SDIO init and reaches ready', () async {
      final camera = FakeCamera();
      final logs = <String>[];
      final session = CameraSession(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        friendlyName: '50ni-image',
        timeout: const Duration(seconds: 1),
        onLog: logs.add,
      );
      final states = <SessionState>[];
      final sub = session.states.listen(states.add);

      final info = await session.connect();
      await Future<void>.delayed(Duration.zero);

      expect(session.state, SessionState.ready);
      expect(session.isReady, isTrue);
      expect(
        states,
        <SessionState>[
          SessionState.connecting,
          SessionState.handshaking,
          SessionState.initializing,
          SessionState.ready,
        ],
      );
      expect(info.cameraName, 'ILCE-7C');
      expect(info.connectionNumber, 1);
      expect(info.mode, SessionMode.ptp);
      expect(info.extDeviceInfo, FakeCamera.syntheticExtDeviceInfo);
      expect(info.deviceInfo?.model, 'ILCE-7C');
      expect(info.deviceInfo?.deviceVersion, '2.03');
      expect(info.deviceInfo?.serialNumber, '0000001');
      expect(
        camera.operations,
        <int>[0x1002, 0x9201, 0x9201, 0x9202, 0x9201, 0x1001],
      );
      expect(
        camera.requests.map((r) => r.params).toList()[1],
        <int>[1, 0, 0],
      );
      expect(
        camera.requests.map((r) => r.params).toList()[3],
        <int>[300],
      );
      final logText = logs.join('\n');
      expect(logText, contains('SDIO_GetExtDeviceInfo 返回 16B'));
      expect(logText, contains('设备信息：SONY ILCE-7C 固件=2.03'));

      // Live events after ready are forwarded to session.events.
      final event = CameraEvent(
        code: EventCode.sdieObjectPropChanged,
        transactionId: 0,
        params: const <int>[1],
      );
      final next = session.events.first.timeout(const Duration(seconds: 1));
      camera.emitEvent(event);
      expect((await next).code, 0xC203);

      await session.close();
      expect(session.state, SessionState.closed);
      expect(camera.operations.last, OperationCode.closeSession);
      expect(camera.commandClosed, isTrue);
      expect(camera.eventClosed, isTrue);
      expect(states.last, SessionState.closed);
      expect(states, contains(SessionState.closing));
      await sub.cancel();
    });

    test('InitFail throws InitFailException without opening event link',
        () async {
      final camera = FakeCamera(rejectInitReason: 1);
      final session = CameraSession(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
      );

      await expectLater(
        session.connect(),
        throwsA(
          isA<InitFailException>().having((e) => e.reason, 'reason', 1),
        ),
      );
      expect(session.state, SessionState.failed);
      expect(camera.eventTransportsOpened, 0);
      expect(camera.commandClosed, isTrue);
      await session.close();
      expect(session.state, SessionState.closed);
    });

    test('reports failing init stage with response code', () async {
      final camera = FakeCamera(failExtDeviceInfo: true);
      final session = CameraSession(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
      );

      await expectLater(
        session.connect(),
        throwsA(
          isA<SessionException>()
              .having((e) => e.stage, 'stage', 'SDIO_GetExtDeviceInfo')
              .having((e) => e.code, 'code', 0x2005)
              .having((e) => e.message, 'message', contains('被拒')),
        ),
      );
      expect(session.state, SessionState.failed);
      expect(camera.commandClosed, isTrue);
      expect(camera.eventClosed, isTrue);
      await session.close();
    });

    test('SDIO_Connect(3) rejection maps to its own stage', () async {
      final camera = FakeCamera(connectPhase3Code: 0xA101);
      final session = CameraSession(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
      );

      await expectLater(
        session.connect(),
        throwsA(
          isA<SessionException>()
              .having((e) => e.stage, 'stage', 'SDIO_Connect 3')
              .having((e) => e.code, 'code', 0xA101)
              .having((e) => e.message, 'message', contains('Sony(A101)')),
        ),
      );
    });

    test('remote-control mode uses SDIO_OpenSession(1,0)', () async {
      final camera = FakeCamera();
      final session = CameraSession(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
        mode: SessionMode.remoteControl,
        fetchDeviceInfo: false,
      );

      final info = await session.connect();
      expect(info.mode, SessionMode.remoteControl);
      expect(camera.requests.first.opCode, SdioOperationCode.sdioOpenSession);
      expect(camera.requests.first.params, <int>[1, 0]);
      expect(
        camera.operations,
        <int>[0x9210, 0x9201, 0x9201, 0x9202, 0x9201],
      );
      await session.close();
    });

    test('contents-transfer mode uses SDIO_OpenSession(1,1)', () async {
      final camera = FakeCamera();
      final session = CameraSession(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
        mode: SessionMode.contentsTransfer,
        fetchDeviceInfo: false,
      );

      await session.connect();
      expect(camera.requests.first.opCode, SdioOperationCode.sdioOpenSession);
      expect(camera.requests.first.params, <int>[1, 1]);
      await session.close();
    });

    test('malformed DeviceInfo is non-fatal and logged', () async {
      final camera =
          FakeCamera(deviceInfoBytes: Uint8List.fromList(<int>[1, 2]));
      final logs = <String>[];
      final session = CameraSession(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
        onLog: logs.add,
      );

      final info = await session.connect();
      expect(info.deviceInfo, isNull);
      expect(logs.join('\n'), contains('GetDeviceInfo 解析失败（已忽略）'));
      await session.close();
    });

    test('connect twice is rejected', () async {
      final camera = FakeCamera();
      final session = CameraSession(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
        fetchDeviceInfo: false,
      );
      await session.connect();
      await expectLater(session.connect(), throwsStateError);
      await session.close();
    });

    test('event-channel init timeout maps to SessionException stage', () async {
      final camera = FakeCamera(silentEventInitAck: true);
      final session = CameraSession(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(milliseconds: 150),
      );

      await expectLater(
        session.connect(),
        throwsA(
          isA<SessionException>()
              .having((e) => e.stage, 'stage', '连接事件通道')
              .having((e) => e.message, 'message', contains('超时')),
        ),
      );
      expect(session.state, SessionState.failed);
      await session.close();
    });
  });
}
