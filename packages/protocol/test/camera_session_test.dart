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
        <int>[0x1002, 0x9201, 0x9201, 0x9202, 0x9201, 0x1001, 0x9209],
      );
      expect(info.properties.length, 4);
      expect(info.properties.intValue(0xD21E), 200);
      expect(info.properties.intValue(0xD221), 1);
      expect(info.properties.writableCount, 3);
      expect(info.properties[0xD21E]?.form, isA<PropertyEnumeration>());
      expect(info.properties.stringValue(0xD278), contains('liveviewstream'));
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
      expect(logText, contains('属性表：4 项（可写 3，DataIn'));
      expect(session.properties, same(info.properties));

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
        fetchProperties: false,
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

    test('loads properties during init and merges incremental refreshes',
        () async {
      final updated = DevicePropertyRecord(
        code: DevicePropCode.isoSensitivity,
        dataType: PropertyDataType.uint16,
        getSet: PropertyGetSet.readWrite,
        isEnable: PropertyEnableStatus.enabled,
        defaultValue: 100,
        currentValue: 400,
        formFlag: PropertyFormFlag.enumeration,
        form: PropertyEnumeration(
          setValues: const <Object>[100, 200, 400, 800],
          getSetValues: const <Object>[100, 200, 400, 800],
        ),
      );
      const battery = DevicePropertyRecord(
        code: DevicePropCode.batteryLevelIndicator,
        dataType: PropertyDataType.uint8,
        getSet: PropertyGetSet.read,
        isEnable: PropertyEnableStatus.enabled,
        defaultValue: 0,
        currentValue: 87,
      );
      final camera = FakeCamera(
        incrementalPropertyDatasetBytes: DevicePropertyCodec.encode(
          <DevicePropertyRecord>[updated, battery],
        ),
      );
      final logs = <String>[];
      final session = CameraSession(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
        onLog: logs.add,
      );
      await session.connect();
      expect(session.properties.length, 4);

      final merged = await session.refreshProperties();
      expect(merged, 2);
      expect(session.properties.length, 5);
      expect(session.properties.intValue(DevicePropCode.isoSensitivity), 400);
      expect(
        session.properties.intValue(DevicePropCode.batteryLevelIndicator),
        87,
      );
      expect(camera.requests.last.opCode, 0x9209);
      expect(camera.requests.last.params, <int>[1]);
      expect(logs.join('\n'), contains('属性刷新：收到 2 条，累计 5 项'));

      final full = await session.refreshProperties(changesOnly: false);
      expect(full, 4);
      expect(camera.requests.last.params, <int>[0]);
      expect(session.properties.intValue(DevicePropCode.isoSensitivity), 200);
      expect(session.properties.length, 5);
      await session.close();
    });

    test('property fetch failure is non-fatal and logged', () async {
      final camera = FakeCamera(failProperties: true);
      final logs = <String>[];
      final session = CameraSession(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
        onLog: logs.add,
      );
      final info = await session.connect();
      expect(session.state, SessionState.ready);
      expect(info.properties.isEmpty, isTrue);
      expect(logs.join('\n'), contains('SDIO_GetAllExtDevicePropInfo 失败（已忽略）'));
      await session.close();
    });

    test('malformed property dataset is non-fatal and logged', () async {
      final camera = FakeCamera(
        propertyDatasetBytes: Uint8List.fromList(<int>[1, 2, 3]),
      );
      final logs = <String>[];
      final session = CameraSession(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
        onLog: logs.add,
      );
      final info = await session.connect();
      expect(session.state, SessionState.ready);
      expect(info.properties.isEmpty, isTrue);
      expect(
        logs.join('\n'),
        contains('SDIO_GetAllExtDevicePropInfo 解析失败（已忽略）'),
      );
      await session.close();
    });

    test('refreshProperties before ready throws SessionException', () async {
      final session = CameraSession(
        openCommand: () => throw StateError('not opened'),
        openEvent: () => throw StateError('not opened'),
      );
      await expectLater(
        session.refreshProperties(),
        throwsA(
          isA<SessionException>()
              .having((e) => e.stage, 'stage', 'SDIO_GetAllExtDevicePropInfo')
              .having((e) => e.message, 'message', contains('尚未就绪')),
        ),
      );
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

  group('CameraSession raw / object / control helpers', () {
    test('executeRaw before ready throws SessionException', () async {
      final session = CameraSession(
        openCommand: () => throw StateError('not opened'),
        openEvent: () => throw StateError('not opened'),
      );
      expect(
        () => session.executeRaw(opCode: OperationCode.getStorageIds),
        throwsA(
          isA<SessionException>()
              .having((e) => e.stage, 'stage', 'op=0x1004')
              .having((e) => e.message, 'message', contains('尚未就绪')),
        ),
      );
    });

    test('getStorageIds / getObjectHandles decode lists and map errors',
        () async {
      final camera = FakeCamera(
        storageIds: const <int>[0x80000001, 0x00010001],
        objectHandlesByStorage: const <int, List<int>>{
          0x80000001: <int>[10, 11],
        },
      );
      final session = newTestSession(camera);
      await session.connect();

      expect(await session.getStorageIds(), <int>[0x80000001, 0x00010001]);
      expect(camera.requests.last.opCode, OperationCode.getStorageIds);
      expect(await session.getObjectHandles(0x80000001), <int>[10, 11]);
      expect(camera.requests.last.params, <int>[0x80000001, 0, 0]);
      expect(await session.getObjectHandles(0x00010001), isEmpty);
      await session.close();

      final rejecting = FakeCamera(rejections: const <int, int>{
        OperationCode.getStorageIds: 0x2013,
        OperationCode.getObjectHandles: 0x2013,
      });
      final session2 = newTestSession(rejecting);
      await session2.connect();
      await expectLater(
        session2.getStorageIds(),
        throwsA(
          isA<SessionException>()
              .having((e) => e.stage, 'stage', 'GetStorageIDs')
              .having((e) => e.code, 'code', 0x2013)
              .having(
                  (e) => e.message, 'message', contains('StoreNotAvailable')),
        ),
      );
      await expectLater(
        session2.getObjectHandles(1),
        throwsA(
          isA<SessionException>()
              .having((e) => e.stage, 'stage', 'GetObjectHandles')
              .having((e) => e.code, 'code', 0x2013),
        ),
      );
      await session2.close();
    });

    test('getObjectInfo decodes dataset and maps invalid handle / bad payload',
        () async {
      final info = testObjectInfo();
      final camera = FakeCamera(
        objectInfos: <int, Uint8List>{42: info.encode()},
      );
      final session = newTestSession(camera);
      await session.connect();

      final decoded = await session.getObjectInfo(42);
      expect(decoded.filename, info.filename);
      expect(decoded.objectFormat, 0x3804);
      expect(decoded.formatName, 'ARW');
      expect(camera.requests.last.params, <int>[42]);

      await expectLater(
        session.getObjectInfo(43),
        throwsA(
          isA<SessionException>()
              .having((e) => e.stage, 'stage', 'GetObjectInfo')
              .having((e) => e.code, 'code', 0x2009)
              .having(
                  (e) => e.message, 'message', contains('InvalidObjectHandle')),
        ),
      );
      await session.close();

      final malformed = FakeCamera(
        objectInfos: <int, Uint8List>{
          5: Uint8List.fromList(<int>[1, 2]),
        },
      );
      final session2 = newTestSession(malformed);
      await session2.connect();
      await expectLater(
        session2.getObjectInfo(5),
        throwsA(isA<SessionException>()
            .having((e) => e.stage, 'stage', 'GetObjectInfo')
            .having((e) => e.message, 'message', contains('解析失败'))),
      );
      await session2.close();
    });

    test('deleteObject returns raw response and removes known handles',
        () async {
      final camera = FakeCamera(
        storageIds: const <int>[1],
        objectHandlesByStorage: const <int, List<int>>{
          1: <int>[42],
        },
        objectInfos: <int, Uint8List>{42: testObjectInfo().encode()},
      );
      final session = newTestSession(camera);
      await session.connect();

      final ok = await session.deleteObject(42);
      expect(ok.isOk, isTrue);
      expect(camera.deletedHandles, <int>[42]);
      expect(camera.requests.last.params, <int>[42]);
      expect(await session.getObjectHandles(1), isEmpty);

      final invalid = await session.deleteObject(99);
      expect(invalid.isOk, isFalse);
      expect(invalid.responseCode, 0x2009);
      await session.close();
    });

    test('controlDevice writes LE DataOut with width 1/2/4', () async {
      final camera = FakeCamera();
      final session = newTestSession(camera);
      await session.connect();

      final down = await session.controlDevice(
        ControlCode.movieRecButton,
        ControlValue.buttonDown,
      );
      expect(down.isOk, isTrue);
      final req = camera.requests.last;
      expect(req.opCode, SdioOperationCode.sdioControlDevice);
      expect(req.dataPhase, DataPhase.dataOut);
      expect(req.params, <int>[ControlCode.movieRecButton]);
      expect(camera.dataOutByTid[req.transactionId], <int>[2, 0]);
      expect(camera.controlCalls.last.controlCode, 0xD2C8);
      expect(camera.controlCalls.last.value, ControlValue.buttonDown);

      await session.controlDevice(ControlCode.s1Button, 7, width: 1);
      expect(camera.dataOutByTid[camera.requests.last.transactionId], <int>[7]);
      expect(camera.controlCalls.last.value, 7);

      await session.controlDevice(ControlCode.s2Button, 0x01020304, width: 4);
      expect(camera.dataOutByTid[camera.requests.last.transactionId],
          <int>[4, 3, 2, 1]);
      expect(camera.controlCalls.last.value, 0x0304);

      expect(
        () => session.controlDevice(ControlCode.s1Button, 1, width: 3),
        throwsArgumentError,
      );
      await session.close();
    });

    test('setContentsTransferMode sends selectType/mode/additionalInfo',
        () async {
      final camera = FakeCamera();
      final session = newTestSession(camera);
      await session.connect();

      final on = await session.setContentsTransferMode(
        selectType: 2,
        mode: 1,
      );
      expect(on.isOk, isTrue);
      expect(camera.requests.last.opCode,
          SdioOperationCode.sdioSetContentsTransferMode);
      expect(camera.requests.last.params, <int>[2, 1, 0]);
      expect(camera.contentsTransferModes, <List<int>>[
        <int>[2, 1, 0],
      ]);

      await session.setContentsTransferMode(
        selectType: 2,
        mode: 0,
        additionalInfo: 5,
      );
      expect(camera.contentsTransferModes.last, <int>[2, 0, 5]);
      await session.close();
    });
  });
}

CameraSession newTestSession(FakeCamera camera) => CameraSession(
      openCommand: () => camera.newCommandTransport(),
      openEvent: () => camera.newEventTransport(),
      timeout: const Duration(seconds: 1),
    );

PtpObjectInfo testObjectInfo() => PtpObjectInfo(
      storageId: 0x80000001,
      objectFormat: 0x3804,
      protectionStatus: 0,
      objectCompressedSize: 2048,
      thumbFormat: 0x3801,
      thumbCompressedSize: 512,
      thumbPixWidth: 160,
      thumbPixHeight: 120,
      imagePixWidth: 6000,
      imagePixHeight: 4000,
      imageBitDepth: 14,
      parentObject: 0,
      associationType: 0,
      associationDesc: 0,
      sequenceNumber: 0,
      filename: 'DSC00001.ARW',
      creationDate: '20261229T101112',
      modificationDate: '20261229T101112+0800',
      keywords: '',
    );
