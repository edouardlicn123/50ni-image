import 'dart:typed_data';

import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

import 'support/fake_camera.dart';

PtpObjectInfo objectInfo({
  String filename = 'TEST0001.MP4',
  String creationDate = '20261229T120000',
}) =>
    PtpObjectInfo(
      storageId: 0x80000001,
      objectFormat: 0xB982,
      protectionStatus: 0,
      objectCompressedSize: 4096,
      thumbFormat: 0x3801,
      thumbCompressedSize: 0,
      thumbPixWidth: 0,
      thumbPixHeight: 0,
      imagePixWidth: 1920,
      imagePixHeight: 1080,
      imageBitDepth: 0,
      parentObject: 0,
      associationType: 0,
      associationDesc: 0,
      sequenceNumber: 0,
      filename: filename,
      creationDate: creationDate,
      modificationDate: creationDate,
      keywords: '',
    );

Future<CameraSession> connectReady(FakeCamera camera) async {
  final session = CameraSession(
    openCommand: () => camera.newCommandTransport(),
    openEvent: () => camera.newEventTransport(),
    timeout: const Duration(seconds: 1),
  );
  await session.connect();
  return session;
}

CameraDiagnostics fastDiagnostics(
  CameraSession session, {
  bool deleteTestObject = true,
  bool runContentsTransfer = false,
  void Function(String line)? onLog,
}) =>
    CameraDiagnostics(
      session,
      onLog: onLog,
      recordDuration: const Duration(milliseconds: 1),
      settleDelay: const Duration(milliseconds: 1),
      sampleStep: const Duration(milliseconds: 1),
      sampleSteps: 1,
      pollStep: const Duration(milliseconds: 1),
      deleteTestObject: deleteTestObject,
      runContentsTransfer: runContentsTransfer,
    );

void main() {
  group('CameraDiagnostics.refreshIncremental', () {
    test('parses 8-byte header, merges records and logs layout', () async {
      const battery = DevicePropertyRecord(
        code: DevicePropCode.batteryLevelIndicator,
        dataType: PropertyDataType.uint8,
        getSet: PropertyGetSet.read,
        isEnable: PropertyEnableStatus.enabled,
        defaultValue: 0,
        currentValue: 88,
      );
      final camera = FakeCamera(
        incrementalPropertyDatasetBytes:
            DevicePropertyCodec.encode(const <DevicePropertyRecord>[battery]),
      );
      final session = await connectReady(camera);
      final logs = <String>[];
      final diagnostics = fastDiagnostics(session, onLog: logs.add);

      final records = await diagnostics.refreshIncremental('测试');

      expect(records, isNotNull);
      expect(records!.length, 1);
      expect(records.single.code, DevicePropCode.batteryLevelIndicator);
      expect(session.properties.length, 5);
      expect(
        session.properties.intValue(DevicePropCode.batteryLevelIndicator),
        88,
      );
      final text = logs.join('\n');
      expect(text, contains('0x9209 [1] 测试'));
      expect(text, contains('DataIn=17B'));
      expect(text, contains('头部：recordCount=1 reserved=0'));
      expect(text, contains('按 8B 头解析成功：1 条'));
      await session.close();
    });

    test('empty result with 8-byte zero header returns zero records', () async {
      final camera = FakeCamera(
        incrementalPropertyDatasetBytes: Uint8List(8),
      );
      final session = await connectReady(camera);
      final logs = <String>[];
      final diagnostics = fastDiagnostics(session, onLog: logs.add);

      final records = await diagnostics.refreshIncremental('无变化');

      expect(records, isEmpty);
      expect(session.properties.length, 4);
      final text = logs.join('\n');
      expect(text, contains('DataIn=8B'));
      expect(text, contains('头部：recordCount=0 reserved=0'));
      expect(text, contains('按 8B 头解析成功：0 条'));
      await session.close();
    });

    test('shorter than 8 bytes logs raw hex and returns null', () async {
      final camera = FakeCamera(
        incrementalPropertyDatasetBytes: Uint8List.fromList(<int>[1, 2, 3]),
      );
      final session = await connectReady(camera);
      final logs = <String>[];
      final diagnostics = fastDiagnostics(session, onLog: logs.add);

      final records = await diagnostics.refreshIncremental('短包');

      expect(records, isNull);
      expect(logs.join('\n'), contains('DataIn 不足 8B：010203'));
      await session.close();
    });

    test('declared count mismatch logs failure and returns null', () async {
      // Header declares 2 records but carries none.
      final camera = FakeCamera(
        incrementalPropertyDatasetBytes:
            Uint8List.fromList(<int>[2, 0, 0, 0, 0, 0, 0, 0]),
      );
      final session = await connectReady(camera);
      final logs = <String>[];
      final diagnostics = fastDiagnostics(session, onLog: logs.add);

      final records = await diagnostics.refreshIncremental('坏包');

      expect(records, isNull);
      final text = logs.join('\n');
      expect(text, contains('头部：recordCount=2 reserved=0'));
      expect(text, contains('按 8B 头解析失败：'));
      await session.close();
    });
  });

  group('CameraDiagnostics.runAll', () {
    test('runs experiments A/C/R, clicks movie button and polls mode',
        () async {
      final camera = FakeCamera(
        incrementalPropertyDatasetBytes: Uint8List(8),
        storageIds: const <int>[],
      );
      final session = await connectReady(camera);
      final logs = <String>[];
      final diagnostics = fastDiagnostics(
        session,
        runContentsTransfer: true,
        onLog: logs.add,
      );

      await diagnostics.runAll();

      final text = logs.join('\n');
      expect(text, contains('启动时 MovieRecordingState=0'));
      expect(text, contains('实验 A'));
      expect(text, contains('实验 C'));
      expect(text, contains('实验 R'));
      expect(text, contains('SDIO_SetContentsTransferMode(2,1,0)'));
      expect(text, contains('SDIO_SetContentsTransferMode(2,0,0) 关闭'));

      expect(camera.controlCalls, isNotEmpty);
      expect(
        camera.controlCalls.every(
          (call) => call.controlCode == ControlCode.movieRecButton,
        ),
        isTrue,
      );
      // First call releases a possibly pressed button before anything else.
      expect(camera.controlCalls.first.value, ControlValue.buttonUp);
      expect(
        camera.controlCalls
            .any((call) => call.value == ControlValue.buttonDown),
        isTrue,
      );
      expect(camera.contentsTransferModes.first, <int>[2, 1, 0]);
      expect(camera.contentsTransferModes.last, <int>[2, 0, 0]);
      await session.close();
    });

    test('skips content-transfer experiment when not enabled', () async {
      final camera = FakeCamera(
        incrementalPropertyDatasetBytes: Uint8List(8),
      );
      final session = await connectReady(camera);
      final logs = <String>[];
      final diagnostics = fastDiagnostics(session, onLog: logs.add);

      await diagnostics.runAll();

      expect(camera.contentsTransferModes, isEmpty);
      expect(logs.join('\n'), isNot(contains('实验 R')));
      await session.close();
    });
  });

  group('CameraDiagnostics.enumerate/delete', () {
    test('enumerates objects and deletes a recently created test object',
        () async {
      final now = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      final stamp = '${now.year}${two(now.month)}${two(now.day)}'
          'T${two(now.hour)}${two(now.minute)}${two(now.second)}';
      final info = objectInfo(filename: 'TEST0001.MP4', creationDate: stamp);
      final camera = FakeCamera(
        storageIds: const <int>[0x80000001],
        objectHandlesByStorage: const <int, List<int>>{
          0x80000001: <int>[7],
        },
        objectInfos: <int, Uint8List>{7: info.encode()},
      );
      final session = await connectReady(camera);
      final logs = <String>[];
      final diagnostics = fastDiagnostics(session, onLog: logs.add);

      await diagnostics.runContentsTransferExperiment();

      final text = logs.join('\n');
      expect(text, contains('StorageIDs：80000001（1 个）'));
      expect(text, contains('存储 0x80000001 对象数：1'));
      expect(text, contains('TEST0001.MP4'));
      expect(text, contains('发现最近 15 分钟内生成的对象'));
      expect(camera.deletedHandles, <int>[7]);
      expect(text, contains('已消失'));
      expect(camera.contentsTransferModes, <List<int>>[
        <int>[2, 1, 0],
        <int>[2, 0, 0],
      ]);
      await session.close();
    });

    test('does not delete old objects on the card', () async {
      final info = objectInfo(creationDate: '20200101T000000');
      final camera = FakeCamera(
        storageIds: const <int>[0x80000001],
        objectHandlesByStorage: const <int, List<int>>{
          0x80000001: <int>[9],
        },
        objectInfos: <int, Uint8List>{9: info.encode()},
      );
      final session = await connectReady(camera);
      final logs = <String>[];
      final diagnostics = fastDiagnostics(session, onLog: logs.add);

      await diagnostics.runContentsTransferExperiment();

      expect(camera.deletedHandles, isEmpty);
      expect(logs.join('\n'), contains('不对已有媒体执行删除'));
      await session.close();
    });
  });
}
