import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

import 'support/fake_camera.dart';

Future<CameraSession> _connect(FakeCamera camera) async {
  final session = CameraSession(
    openCommand: () => camera.newCommandTransport(),
    openEvent: () => camera.newEventTransport(),
    timeout: const Duration(seconds: 1),
  );
  await session.connect();
  return session;
}

List<int> _dataOutU16(int value) => <int>[value & 0xFF, (value >> 8) & 0xFF];

DevicePropertyRecord _shootingFileInfoRecord(int raw) => DevicePropertyRecord(
      code: DevicePropCode.shootingFileInfo,
      dataType: PropertyDataType.uint16,
      getSet: PropertyGetSet.read,
      isEnable: PropertyEnableStatus.enabled,
      defaultValue: 0,
      currentValue: raw,
      formFlag: PropertyFormFlag.range,
      form: const PropertyRange(min: 0, max: 65535, step: 1),
    );

DevicePropertyRecord _movieStateRecord(int value) => DevicePropertyRecord(
      code: DevicePropCode.movieRecordingState,
      dataType: PropertyDataType.uint8,
      getSet: PropertyGetSet.read,
      isEnable: PropertyEnableStatus.displayOnly,
      defaultValue: 0,
      currentValue: value,
      formFlag: PropertyFormFlag.range,
      form: const PropertyRange(min: 0, max: 2, step: 1),
    );

DevicePropertyRecord _recordingTimeRecord(int value) => DevicePropertyRecord(
      code: DevicePropCode.recordingTime,
      dataType: PropertyDataType.uint32,
      getSet: PropertyGetSet.read,
      isEnable: PropertyEnableStatus.disabled,
      defaultValue: 0,
      currentValue: value,
      formFlag: PropertyFormFlag.range,
      form: const PropertyRange(min: 0, max: 4294967295, step: 1),
    );

Uint8List _encodeProps(List<DevicePropertyRecord> records) =>
    DevicePropertyCodec.encode(records);

PtpObjectInfo _postViewObjectInfo(int size) => PtpObjectInfo(
      storageId: 0x10001,
      objectFormat: 0x3801,
      protectionStatus: 0,
      objectCompressedSize: size,
      thumbFormat: 0,
      thumbCompressedSize: 0,
      thumbPixWidth: 0,
      thumbPixHeight: 0,
      imagePixWidth: 1024,
      imagePixHeight: 680,
      imageBitDepth: 8,
      parentObject: 0,
      associationType: 0,
      associationDesc: 0,
      sequenceNumber: 0,
      filename: 'DSC00001.JPG',
      creationDate: '',
      modificationDate: '',
      keywords: '',
    );

final Uint8List _jpeg = Uint8List.fromList(
  <int>[0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4, 5, 6, 0xFF, 0xD9],
);

DevicePropertyRecord _focusRecord(int value) => DevicePropertyRecord(
      code: DevicePropCode.focusIndication,
      dataType: PropertyDataType.uint8,
      getSet: PropertyGetSet.read,
      isEnable: PropertyEnableStatus.enabled,
      defaultValue: 0,
      currentValue: value,
    );

/// [CaptureSession] stub that scripts the focus indication, so the focus
/// gate can be tested without a camera.
class _FocusSession implements CaptureSession {
  _FocusSession(this.focusValues) {
    // The cached table already carries the first scripted value, exactly like
    // a live session whose property table was refreshed a moment ago.
    final cached = focusValues.isEmpty ? 0 : (focusValues.first ?? 0);
    _properties.merge(<DevicePropertyRecord>[_focusRecord(cached)]);
  }

  /// Focus value reported by each successive property refresh; the last entry
  /// repeats.
  final List<int?> focusValues;

  final DevicePropertySet _properties =
      DevicePropertySet(<DevicePropertyRecord>[_focusRecord(0)]);

  int _refreshCount = 0;
  int _tid = 0;

  int get refreshCount => _refreshCount;

  @override
  DevicePropertySet get properties => _properties;

  @override
  Stream<CameraEvent> get events => const Stream<CameraEvent>.empty();

  @override
  Future<int> refreshProperties({bool changesOnly = true}) async {
    final index = _refreshCount < focusValues.length
        ? _refreshCount
        : focusValues.length - 1;
    final value = focusValues[index];
    _refreshCount++;
    if (value != null) {
      _properties.merge(<DevicePropertyRecord>[_focusRecord(value)]);
    }
    return 1;
  }

  @override
  Future<TransactionResult> controlDevice(
    int controlCode,
    int value, {
    int width = 2,
    String? label,
  }) async {
    return TransactionResult(
      transactionId: ++_tid,
      responseCode: ResponseCode.ok,
      params: const <int>[],
      data: Uint8List(0),
    );
  }

  @override
  Future<TransactionResult> setProperty(int code, Object value) async {
    throw UnimplementedError();
  }

  @override
  Future<PtpObjectInfo> getObjectInfo(int handle) async {
    throw UnimplementedError();
  }

  @override
  Future<TransactionResult> getPartialObject(
    int handle,
    int offset,
    int size,
  ) async {
    throw UnimplementedError();
  }

  @override
  Future<TransactionResult> freeObjectHandle() async {
    throw UnimplementedError();
  }

  @override
  Future<TransactionResult> setContentsTransferMode({
    int mode = 0,
    int selectType = 2,
    int additionalInfo = 0,
  }) async {
    return TransactionResult(
      transactionId: ++_tid,
      responseCode: ResponseCode.ok,
      params: const <int>[],
      data: Uint8List(0),
    );
  }
}

DevicePropertyRecord _stateRecord(int code, int value) => DevicePropertyRecord(
      code: code,
      dataType: PropertyDataType.uint16,
      getSet: PropertyGetSet.read,
      isEnable: PropertyEnableStatus.enabled,
      defaultValue: value,
      currentValue: value,
    );

/// [CaptureSession] stub that scripts the camera-side state which decides
/// whether the body really took the picture.
class _StateSession implements CaptureSession {
  _StateSession({
    this.focus = 2,
    this.contentsTransfer,
    this.remoteRestriction,
    this.disable,
    this.remainingShots,
    this.remainingShotsAfterShot,
    this.shootingFileInfoAfterShot,
    this.recording,
    this.exposureProgram,
  }) {
    _set(DevicePropCode.focusIndication, focus);
    _properties.merge(<DevicePropertyRecord>[_shootingFileInfoRecord(0)]);
    final transfer = contentsTransfer;
    if (transfer != null) {
      _set(DevicePropCode.contentsTransferEnableStatus, transfer);
    }
    final restriction = remoteRestriction;
    if (restriction != null) {
      _set(DevicePropCode.remoteControlRestrictionStatus, restriction);
    }
    final disabled = disable;
    if (disabled != null) {
      _set(DevicePropCode.disableIndication, disabled);
    }
    final shots = remainingShots;
    if (shots != null) {
      _set(DevicePropCode.mediaSlot1RemainingNumberShots, shots);
    }
    final state = recording;
    if (state != null) {
      _set(DevicePropCode.movieRecordingState, state);
    }
    final program = exposureProgram;
    if (program != null) {
      _set(DevicePropCode.exposureProgramMode, program);
    }
  }

  int focus;
  int? contentsTransfer;
  int? remoteRestriction;
  int? disable;
  int? remainingShots;

  /// Counter value after the shutter was released. `null` keeps the camera
  /// at [remainingShots], which means the body took no picture.
  int? remainingShotsAfterShot;

  /// `0xD215 shootingFileInfo` raw value after the shutter was released;
  /// bit15 (`0x8000`) means a shot file is ready.
  int? shootingFileInfoAfterShot;

  /// `0xD21D movieRecordingState`.
  int? recording;

  /// `0x500E exposureProgramMode`.
  int? exposureProgram;

  /// Set once the shutter sequence completed.
  bool shot = false;

  /// `SDIO_SetContentsTransferMode (0x9212)` calls as `[mode, selectType,
  /// additionalInfo]`.
  final List<List<int>> contentsTransferCalls = <List<int>>[];

  /// Control codes in arrival order.
  final List<int> controlCodes = <int>[];

  /// `changesOnly` argument of every `refreshProperties` call in order.
  final List<bool> refreshChangesOnly = <bool>[];

  final DevicePropertySet _properties = DevicePropertySet();
  int _tid = 0;

  void _set(int code, int value) {
    _properties.merge(<DevicePropertyRecord>[_stateRecord(code, value)]);
  }

  @override
  DevicePropertySet get properties => _properties;

  @override
  Stream<CameraEvent> get events => const Stream<CameraEvent>.empty();

  @override
  Future<int> refreshProperties({bool changesOnly = true}) async {
    refreshChangesOnly.add(changesOnly);
    if (shot && remainingShotsAfterShot != null) {
      _set(
        DevicePropCode.mediaSlot1RemainingNumberShots,
        remainingShotsAfterShot!,
      );
    }
    if (shot && shootingFileInfoAfterShot != null) {
      _properties
          .merge(<DevicePropertyRecord>[_shootingFileInfoRecord(shootingFileInfoAfterShot!)]);
    }
    return _properties.length;
  }

  @override
  Future<TransactionResult> controlDevice(
    int controlCode,
    int value, {
    int width = 2,
    String? label,
  }) async {
    controlCodes.add(controlCode);
    if (controlCode == ControlCode.s2Button &&
        value == ControlValue.buttonUp) {
      shot = true;
    }
    return TransactionResult(
      transactionId: ++_tid,
      responseCode: ResponseCode.ok,
      params: const <int>[],
      data: Uint8List(0),
    );
  }

  @override
  Future<TransactionResult> setContentsTransferMode({
    int mode = 0,
    int selectType = 2,
    int additionalInfo = 0,
  }) async {
    contentsTransferCalls.add(<int>[mode, selectType, additionalInfo]);
    contentsTransfer = mode == 1 ? 1 : 0;
    _set(DevicePropCode.contentsTransferEnableStatus, contentsTransfer!);
    return TransactionResult(
      transactionId: ++_tid,
      responseCode: ResponseCode.ok,
      params: const <int>[],
      data: Uint8List(0),
    );
  }

  @override
  Future<TransactionResult> setProperty(int code, Object value) async =>
      throw UnimplementedError();

  @override
  Future<PtpObjectInfo> getObjectInfo(int handle) async =>
      throw SessionException(
        'GetObjectInfo',
        '未找到对象 0x${handle.toRadixString(16)}',
        code: 0x2009,
      );

  @override
  Future<TransactionResult> getPartialObject(
    int handle,
    int offset,
    int size,
  ) async =>
      throw UnimplementedError();

  @override
  Future<TransactionResult> freeObjectHandle() async =>
      throw UnimplementedError();
}

void main() {
  group('ShootingController (M4-1)', () {
    test('captureStill runs S1 down -> S2 down/up -> S1 up in order', () async {
      final camera = FakeCamera();
      final session = await _connect(camera);
      final waits = <Duration>[];
      final controller = ShootingController(
        session,
        wait: (duration) async => waits.add(duration),
      );

      final result = await controller.captureStill(fetchPostView: false);

      expect(result.s2ResponseCode, ResponseCode.ok);
      expect(result.postView, isNull);
      expect(result.postViewError, isNull);
      expect(
        camera.controlCalls.map((c) => (c.controlCode, c.value)).toList(),
        <(int, int?)>[
          (ControlCode.s1Button, ControlValue.buttonDown),
          (ControlCode.s2Button, ControlValue.buttonDown),
          (ControlCode.s2Button, ControlValue.buttonUp),
          (ControlCode.s1Button, ControlValue.buttonUp),
        ],
      );
      expect(
        camera.controlCalls.map((c) => c.data).toList(),
        <List<int>>[
          _dataOutU16(2),
          _dataOutU16(2),
          _dataOutU16(1),
          _dataOutU16(1),
        ],
      );
      // 固定的 900 ms 盲等已被合焦门控取代：现在最多等 220 ms 起、
      // 每 110 ms 轮询一次 0xD213。
      expect(
        waits.every((d) => d <= const Duration(milliseconds: 220)),
        isTrue,
        reason: '不应再有固定的长盲等，实际：$waits',
      );
      expect(
        waits.sublist(waits.length - 3),
        <Duration>[
          const Duration(milliseconds: 80),
          const Duration(milliseconds: 40),
          const Duration(milliseconds: 60),
        ],
      );
      await session.close();
    });

    test('合焦门控：相机报告已合焦时直接按下 S2，不做固定盲等', () async {
      final session = _FocusSession(<int?>[2]);
      final waits = <Duration>[];
      final controller = ShootingController(
        session,
        wait: (duration) async => waits.add(duration),
        // 打开日志才会跑拍后诊断刷新；此时刷新次数应为 1（仅诊断），
        // 证明合焦门控本身一次属性都没读。
        onLog: (_) {},
      );

      final result = await controller.captureStill(fetchPostView: false);

      expect(result.s2ResponseCode, ResponseCode.ok);
      expect(
        session.refreshCount,
        1,
        reason: '合焦门控没有再读属性，只有拍后诊断刷新了一次',
      );
      expect(
        waits,
        <Duration>[
          const Duration(milliseconds: 80),
          const Duration(milliseconds: 40),
          const Duration(milliseconds: 60),
        ],
      );
    });

    test('合焦门控：未合焦时轮询 0xD213，命中后立即继续', () async {
      final session = _FocusSession(<int?>[3, 2]);
      final waits = <Duration>[];
      final controller = ShootingController(
        session,
        wait: (duration) async => waits.add(duration),
      );

      final result = await controller.captureStill(fetchPostView: false);

      expect(result.s2ResponseCode, ResponseCode.ok);
      expect(session.refreshCount, 2);
      expect(waits.first, const Duration(milliseconds: 220));
      expect(
        waits.contains(const Duration(milliseconds: 900)),
        isFalse,
        reason: '不应回到固定盲等',
      );
    });

    test('合焦门控：始终不合焦时也在上限内继续按下快门', () async {
      final session = _FocusSession(<int?>[3]);
      final waits = <Duration>[];
      final controller = ShootingController(
        session,
        wait: (duration) async => waits.add(duration),
      );

      final result = await controller.captureStill(fetchPostView: false);

      expect(result.s2ResponseCode, ResponseCode.ok);
      expect(session.refreshCount, lessThanOrEqualTo(4));
      expect(
        waits.every((d) => d <= const Duration(milliseconds: 220)),
        isTrue,
      );
    });

    test('S2 rejection still releases S2 and S1 and reports a hint', () async {
      final camera = FakeCamera(
        controlRejections: <int, int>{
          ControlCode.s2Button: 0x2019, // DeviceBusy
        },
      );
      final session = await _connect(camera);
      final controller = ShootingController(
        session,
        wait: (_) async {},
      );

      await expectLater(
        controller.captureStill(fetchPostView: false),
        throwsA(
          isA<CaptureException>()
              .having((e) => e.stage, 'stage', 'S2 全按')
              .having((e) => e.code, 'code', 0x2019)
              .having((e) => e.hint, 'hint', contains('相机忙')),
        ),
      );

      expect(
        camera.controlAttempts.map((c) => (c.controlCode, c.value)).toList(),
        <(int, int?)>[
          (ControlCode.s1Button, ControlValue.buttonDown),
          (ControlCode.s2Button, ControlValue.buttonDown),
          (ControlCode.s2Button, ControlValue.buttonUp),
          (ControlCode.s1Button, ControlValue.buttonUp),
        ],
      );
      // Only S1 down and S1 up were accepted by the fake camera.
      expect(
        camera.controlCalls.map((c) => c.controlCode).toList(),
        <int>[ControlCode.s1Button, ControlCode.s1Button],
      );
      await session.close();
    });

    test('halfPress/releaseHalfPress and requestOneShooting send the codes',
        () async {
      final camera = FakeCamera();
      final session = await _connect(camera);
      final controller = ShootingController(session, wait: (_) async {});

      await controller.halfPress();
      await controller.releaseHalfPress();
      final one = await controller.requestOneShooting();

      expect(one.isOk, isTrue);
      expect(
        camera.controlCalls.map((c) => (c.controlCode, c.value)).toList(),
        <(int, int?)>[
          (ControlCode.s1Button, ControlValue.buttonDown),
          (ControlCode.s1Button, ControlValue.buttonUp),
          (ControlCode.requestOneShooting, ControlValue.buttonDown),
        ],
      );
      await session.close();
    });

    test(
        'captureStill downloads PostView via GetObjectInfo(0xFFFFC001) '
        'without relying on 0xD215', () async {
      late FakeCamera camera;
      final infoBytes = _encodeProps(<DevicePropertyRecord>[
        _shootingFileInfoRecord(0),
      ]);
      camera = FakeCamera(
        propertyDatasetBytes: infoBytes,
        incrementalPropertyDatasetBytes: infoBytes,
        objectPayloads: <int, Uint8List>{
          PostViewClient.postViewHandle: _jpeg,
        },
        onControl: (controlCode, value) {
          if (controlCode == ControlCode.s2Button &&
              value == ControlValue.buttonUp) {
            // Like the A7C: the object only appears at 0xFFFFC001 after the
            // shutter; 0xD215 is never marked ready in this test.
            camera.objectInfos[PostViewClient.postViewHandle] =
                _postViewObjectInfo(_jpeg.length).encode();
          }
        },
      );
      final session = await _connect(camera);
      final logs = <String>[];
      final controller = ShootingController(
        session,
        wait: (_) async {},
        postViewChunkSize: 4,
        postViewMaxBytes: 64,
        postViewPollInterval: const Duration(milliseconds: 5),
        postViewTimeout: const Duration(milliseconds: 500),
        onLog: logs.add,
      );

      final result = await controller.captureStill();

      expect(result.s2ResponseCode, ResponseCode.ok);
      expect(result.postViewError, isNull);
      expect(result.postView, isNotNull);
      expect(result.postView!.filename, 'DSC00001.JPG');
      expect(result.postView!.declaredBytes, _jpeg.length);
      expect(result.postView!.jpeg, _jpeg);
      expect(logs.join('\n'), contains('PostView 获取成功'));
      expect(logs.join('\n'), contains('PostView 句柄已释放（0x920C）'));
      expect(camera.operations, contains(SdioOperationCode.sdioFreeObjectHandle));
      expect(
        camera.partialObjectCalls
            .map((c) => (c.handle, c.offset, c.size))
            .toList(),
        <(int, int, int)>[
          (PostViewClient.postViewHandle, 0, 4),
          (PostViewClient.postViewHandle, 4, 4),
          (PostViewClient.postViewHandle, 8, 4),
        ],
      );
      await session.close();
    });

    test('PostView timeout keeps the capture result and reports details',
        () async {
      final infoBytes = _encodeProps(<DevicePropertyRecord>[
        _shootingFileInfoRecord(0),
      ]);
      final camera = FakeCamera(
        propertyDatasetBytes: infoBytes,
        incrementalPropertyDatasetBytes: infoBytes,
      );
      final session = await _connect(camera);
      final controller = ShootingController(
        session,
        wait: (_) async {},
        postViewPollInterval: const Duration(milliseconds: 5),
        postViewTimeout: const Duration(milliseconds: 60),
        fallbackRequestOneShooting: false,
      );

      final result = await controller.captureStill();

      expect(result.s2ResponseCode, ResponseCode.ok);
      expect(result.postView, isNull);
      expect(result.postViewError, contains('等待新拍预览(0xD215)'));
      expect(result.postViewError, contains('0xD215=0x0000'));
      expect(result.postViewError, contains('0xFFFFC001'));
      expect(camera.operations, contains(SdioOperationCode.sdioFreeObjectHandle));
      await session.close();
    });

    test('PostView succeeds even when 0x920C release is rejected', () async {
      late FakeCamera camera;
      final infoBytes = _encodeProps(<DevicePropertyRecord>[
        _shootingFileInfoRecord(0),
      ]);
      camera = FakeCamera(
        propertyDatasetBytes: infoBytes,
        incrementalPropertyDatasetBytes: infoBytes,
        rejections: <int, int>{
          SdioOperationCode.sdioFreeObjectHandle: 0x2005,
        },
        objectPayloads: <int, Uint8List>{
          PostViewClient.postViewHandle: _jpeg,
        },
        onControl: (controlCode, value) {
          if (controlCode == ControlCode.s2Button &&
              value == ControlValue.buttonUp) {
            camera.objectInfos[PostViewClient.postViewHandle] =
                _postViewObjectInfo(_jpeg.length).encode();
          }
        },
      );
      final session = await _connect(camera);
      final logs = <String>[];
      final controller = ShootingController(
        session,
        wait: (_) async {},
        postViewChunkSize: 4,
        postViewMaxBytes: 64,
        postViewPollInterval: const Duration(milliseconds: 5),
        postViewTimeout: const Duration(milliseconds: 500),
        onLog: logs.add,
      );

      final result = await controller.captureStill();

      expect(result.postViewError, isNull);
      expect(result.postView?.jpeg, _jpeg);
      expect(logs.join('\n'), contains('PostView 句柄释放被拒（0x920C）'));
      await session.close();
    });

    test('falls back to RequestOneShooting when S1/S2 yields no preview',
        () async {
      late FakeCamera camera;
      final infoBytes = _encodeProps(<DevicePropertyRecord>[
        _shootingFileInfoRecord(0),
      ]);
      camera = FakeCamera(
        propertyDatasetBytes: infoBytes,
        incrementalPropertyDatasetBytes: infoBytes,
        objectPayloads: <int, Uint8List>{
          PostViewClient.postViewHandle: _jpeg,
        },
        onControl: (controlCode, value) {
          if (controlCode == ControlCode.requestOneShooting &&
              value == ControlValue.buttonUp) {
            camera.objectInfos[PostViewClient.postViewHandle] =
                _postViewObjectInfo(_jpeg.length).encode();
          }
        },
      );
      final session = await _connect(camera);
      final logs = <String>[];
      final controller = ShootingController(
        session,
        wait: (_) async {},
        postViewChunkSize: 4,
        postViewMaxBytes: 64,
        postViewPollInterval: const Duration(milliseconds: 5),
        postViewTimeout: const Duration(milliseconds: 60),
        onLog: logs.add,
      );

      final result = await controller.captureStill();

      expect(result.postViewError, isNull);
      expect(result.postView?.jpeg, _jpeg);
      expect(logs.join('\n'), contains('RequestOneShooting(0xD2C7) 备选触发'));
      expect(
        camera.controlCalls.any(
          (c) =>
              c.controlCode == ControlCode.requestOneShooting &&
              c.value == ControlValue.buttonDown,
        ),
        isTrue,
      );
      await session.close();
    });

    test('PostView ignores a stale preview already present before the shot',
        () async {
      final infoBytes = _encodeProps(<DevicePropertyRecord>[
        _shootingFileInfoRecord(0),
      ]);
      final staleInfo = _postViewObjectInfo(_jpeg.length);
      final camera = FakeCamera(
        propertyDatasetBytes: infoBytes,
        incrementalPropertyDatasetBytes: infoBytes,
        objectInfos: <int, Uint8List>{
          PostViewClient.postViewHandle: staleInfo.encode(),
        },
        objectPayloads: <int, Uint8List>{
          PostViewClient.postViewHandle: _jpeg,
        },
      );
      final session = await _connect(camera);
      final controller = ShootingController(
        session,
        wait: (_) async {},
        postViewPollInterval: const Duration(milliseconds: 5),
        postViewTimeout: const Duration(milliseconds: 60),
        fallbackRequestOneShooting: false,
      );

      final result = await controller.captureStill();

      expect(result.s2ResponseCode, ResponseCode.ok);
      expect(result.postView, isNull);
      expect(result.postViewError, contains('仍是旧预览'));
      expect(result.postViewError, contains('DSC00001.JPG'));
      await session.close();
    });
    test('拍摄前发现内容传送模式（0xD295=1）时自动关闭，机身恢复可拍摄',
        () async {
      final session = _StateSession(contentsTransfer: 1);
      final logs = <String>[];
      final controller = ShootingController(
        session,
        wait: (_) async {},
        onLog: logs.add,
      );

      await controller.captureStill(fetchPostView: false);

      expect(
        session.contentsTransferCalls,
        <List<int>>[
          <int>[0, 2, 0],
        ],
      );
      expect(logs.join('\n'), contains('已关闭内容传送模式'));
    });

    test('剩余张数未变说明机身没出片，按相机状态给出可读原因', () async {
      final session = _StateSession(
        focus: 1,
        remainingShots: 100,
      );
      final controller = ShootingController(
        session,
        wait: (_) async {},
        shotConfirmTimeout: const Duration(milliseconds: 60),
        shotPollInterval: const Duration(milliseconds: 5),
        fallbackRequestOneShooting: false,
      );

      final result = await controller.captureStill();

      expect(result.shotConfirmed, isFalse);
      expect(result.noShot, isNotNull);
      expect(result.noShot!.reason, NoShotReason.notFocused);
      expect(result.postViewError, contains('未出片'));
      expect(result.postViewError, contains('未确认合焦'));
      expect(result.noShot!.details, contains('剩余张数未变'));
    });

    test('机身限制遥控拍摄或禁用操作时给出对应原因', () async {
      final restricted = _StateSession(
        focus: 2,
        remoteRestriction: 1,
        remainingShots: 100,
      );
      final restrictedController = ShootingController(
        restricted,
        wait: (_) async {},
        shotConfirmTimeout: const Duration(milliseconds: 60),
        shotPollInterval: const Duration(milliseconds: 5),
        fallbackRequestOneShooting: false,
      );

      final restrictedResult = await restrictedController.captureStill();

      expect(
        restrictedResult.noShot?.reason,
        NoShotReason.remoteControlRestricted,
      );

      final disabled = _StateSession(
        focus: 2,
        disable: 1,
        remainingShots: 100,
      );
      final disabledController = ShootingController(
        disabled,
        wait: (_) async {},
        shotConfirmTimeout: const Duration(milliseconds: 60),
        shotPollInterval: const Duration(milliseconds: 5),
        fallbackRequestOneShooting: false,
      );

      final disabledResult = await disabledController.captureStill();

      expect(disabledResult.noShot?.reason, NoShotReason.disabledByCamera);
    });

    test('相机正在录像时直接失败，不按快门（机身不响应静态快门）', () async {
      final session = _StateSession(
        focus: 2,
        recording: 1,
        exposureProgram: 0x78053,
        remainingShots: 0,
      );
      final logs = <String>[];
      final controller = ShootingController(
        session,
        wait: (_) async {},
        onLog: logs.add,
      );

      final result = await controller.captureStill();

      expect(session.controlCodes, isEmpty);
      expect(result.noShot?.reason, NoShotReason.cameraRecording);
      expect(result.postViewError, contains('正在录像'));
      expect(logs.join('\n'), contains('相机正在录像，未按下快门'));
    });

    test('剩余张数下降说明机身已出片：不再补发第二次触发', () async {
      final session = _StateSession(
        focus: 2,
        remainingShots: 100,
        remainingShotsAfterShot: 99,
      );
      final controller = ShootingController(
        session,
        wait: (_) async {},
        shotConfirmTimeout: const Duration(milliseconds: 200),
        shotPollInterval: const Duration(milliseconds: 5),
        postViewTimeout: const Duration(milliseconds: 60),
      );

      final result = await controller.captureStill();

      expect(result.shotConfirmed, isTrue);
      expect(result.noShot, isNull);
      expect(result.postViewError, contains('已出片'));
      expect(
        session.controlCodes.contains(ControlCode.requestOneShooting),
        isFalse,
      );
    });

    test('0xD215 bit15 就绪即确认出片：剩余张数未变也不补发触发', () async {
      final session = _StateSession(
        focus: 2,
        remainingShots: 100,
        shootingFileInfoAfterShot: 0x8001,
      );
      final events = <String>[];
      final controller = ShootingController(
        session,
        wait: (_) async {},
        shotConfirmTimeout: const Duration(milliseconds: 200),
        shotPollInterval: const Duration(milliseconds: 5),
        postViewTimeout: const Duration(milliseconds: 60),
        onShutterReleased: () => events.add('shutter'),
        onShotConfirmed: () => events.add('confirmed'),
      );

      final result = await controller.captureStill();

      expect(result.shotConfirmed, isTrue);
      expect(result.noShot, isNull);
      expect(events, <String>['shutter', 'confirmed']);
      expect(result.postViewError, contains('已出片'));
      expect(
        session.controlCodes.contains(ControlCode.requestOneShooting),
        isFalse,
      );
      // 首探必须读全表，否则只报增量属性的机身会漏掉 0xD215 / 0xD249。
      expect(session.refreshChangesOnly.first, isFalse);
    });

    test('机身明确禁用拍摄时不补发 RequestOneShooting，也不报已拍摄', () async {
      final session = _StateSession(
        focus: 2,
        disable: 1,
        remainingShots: 100,
      );
      var confirmed = false;
      final controller = ShootingController(
        session,
        wait: (_) async {},
        shotConfirmTimeout: const Duration(milliseconds: 60),
        shotPollInterval: const Duration(milliseconds: 5),
        onShotConfirmed: () => confirmed = true,
      );

      final result = await controller.captureStill();

      expect(result.shotConfirmed, isFalse);
      expect(result.noShot?.reason, NoShotReason.disabledByCamera);
      expect(confirmed, isFalse);
      expect(
        session.controlCodes.contains(ControlCode.requestOneShooting),
        isFalse,
        reason: '机身已明确拒绝拍摄时不得再触发一次',
      );
      expect(session.refreshChangesOnly.first, isFalse);
    });
  });

  group('RecordingController (M4-2)', () {
    test('start taps MovieRecButton and confirms via event-driven refresh',
        () async {
      late FakeCamera camera;
      final initial = _encodeProps(<DevicePropertyRecord>[
        _movieStateRecord(0),
        _recordingTimeRecord(0),
      ]);
      camera = FakeCamera(
        propertyDatasetBytes: initial,
        incrementalPropertyDatasetBytes: initial,
        onControl: (controlCode, value) {
          if (controlCode == ControlCode.movieRecButton &&
              value == ControlValue.buttonDown) {
            final updated = _encodeProps(<DevicePropertyRecord>[
              _movieStateRecord(1),
              _recordingTimeRecord(12),
            ]);
            camera.propertyDatasetBytes = updated;
            camera.incrementalPropertyDatasetBytes = updated;
            camera.emitEvent(
              CameraEvent(
                code: EventCode.sdieObjectPropChanged,
                transactionId: 0xFFFFFFFF,
                params: const <int>[0],
              ),
            );
          }
        },
      );
      final session = await _connect(camera);
      final controller = RecordingController(
        session,
        wait: (_) async {},
        pollInterval: const Duration(milliseconds: 5),
        confirmTimeout: const Duration(milliseconds: 300),
      );

      final before = await controller.readStatus();
      expect(before.isRecording, isFalse);

      final change = await controller.start();
      expect(change.changed, isTrue);
      expect(change.nowRecording, isTrue);
      expect(change.confirmedByEvent, isTrue);
      expect(change.status.recordingSeconds, 12);
      expect(
        camera.controlCalls.map((c) => (c.controlCode, c.value)).toList(),
        <(int, int?)>[
          (ControlCode.movieRecButton, ControlValue.buttonDown),
          (ControlCode.movieRecButton, ControlValue.buttonUp),
        ],
      );
      await session.close();
    });

    test('start returns unchanged when already recording', () async {
      final initial = _encodeProps(<DevicePropertyRecord>[
        _movieStateRecord(1),
      ]);
      final camera = FakeCamera(
        propertyDatasetBytes: initial,
        incrementalPropertyDatasetBytes: initial,
      );
      final session = await _connect(camera);
      final controller = RecordingController(session, wait: (_) async {});

      final change = await controller.start();
      expect(change.changed, isFalse);
      expect(change.nowRecording, isTrue);
      expect(camera.controlAttempts, isEmpty);
      await session.close();
    });

    test('state change without event is confirmed by polling', () async {
      late FakeCamera camera;
      final initial = _encodeProps(<DevicePropertyRecord>[
        _movieStateRecord(1),
      ]);
      camera = FakeCamera(
        propertyDatasetBytes: initial,
        incrementalPropertyDatasetBytes: initial,
        onControl: (controlCode, value) {
          if (controlCode == ControlCode.movieRecButton &&
              value == ControlValue.buttonUp) {
            Timer(const Duration(milliseconds: 15), () {
              final updated = _encodeProps(<DevicePropertyRecord>[
                _movieStateRecord(0),
              ]);
              camera.propertyDatasetBytes = updated;
              camera.incrementalPropertyDatasetBytes = updated;
            });
          }
        },
      );
      final session = await _connect(camera);
      final controller = RecordingController(
        session,
        wait: (_) async {},
        pollInterval: const Duration(milliseconds: 5),
        confirmTimeout: const Duration(milliseconds: 300),
      );

      final change = await controller.stop();
      expect(change.changed, isTrue);
      expect(change.nowRecording, isFalse);
      expect(change.confirmedByEvent, isFalse);
      await session.close();
    });

    test('unconfirmed state change times out with a hint', () async {
      final initial = _encodeProps(<DevicePropertyRecord>[
        _movieStateRecord(0),
      ]);
      final camera = FakeCamera(
        propertyDatasetBytes: initial,
        incrementalPropertyDatasetBytes: initial,
      );
      final session = await _connect(camera);
      final controller = RecordingController(
        session,
        wait: (_) async {},
        pollInterval: const Duration(milliseconds: 5),
        confirmTimeout: const Duration(milliseconds: 50),
      );

      await expectLater(
        controller.start(),
        throwsA(
          isA<CaptureException>()
              .having((e) => e.stage, 'stage', '录像状态确认(0xD21D)')
              .having((e) => e.hint, 'hint', contains('视频')),
        ),
      );
      await session.close();
    });

    test('MovieRecButton rejection surfaces a control hint', () async {
      final initial = _encodeProps(<DevicePropertyRecord>[
        _movieStateRecord(0),
      ]);
      final camera = FakeCamera(
        propertyDatasetBytes: initial,
        incrementalPropertyDatasetBytes: initial,
        controlRejections: <int, int>{
          ControlCode.movieRecButton: 0x200F,
        },
      );
      final session = await _connect(camera);
      final controller = RecordingController(session, wait: (_) async {});

      await expectLater(
        controller.start(),
        throwsA(
          isA<CaptureException>()
              .having((e) => e.stage, 'stage', 'MovieRecButton 按下')
              .having((e) => e.code, 'code', 0x200F)
              .having((e) => e.hint, 'hint', contains('AccessDenied')),
        ),
      );
      await session.close();
    });
  });

  group('PropertyEditor (M4-3)', () {
    test('describes golden A7C parameters with options and labels', () async {
      final payload =
          File('test/fixtures/a7c_2.03_properties.bin').readAsBytesSync();
      final props = DevicePropertySet.decode(Uint8List.fromList(payload));

      final aperture = PropertyControl.describe(props, DevicePropCode.fNumber)!;
      expect(aperture.isWritable, isTrue);
      expect(aperture.currentLabel, 'F2.8');
      expect(aperture.options, hasLength(16));
      expect(aperture.options.first.label, 'F2.8');

      final shutter =
          PropertyControl.describe(props, DevicePropCode.shutterSpeed)!;
      expect(shutter.currentLabel, '1/250 s');
      expect(shutter.options, hasLength(55));

      final iso =
          PropertyControl.describe(props, DevicePropCode.isoSensitivity)!;
      expect(iso.currentLabel, 'AUTO');
      expect(iso.options, hasLength(38));
      expect(iso.options.any((o) => o.label == 'ISO 100'), isTrue);

      final ev = PropertyControl.describe(
        props,
        DevicePropCode.exposureBiasCompensation,
      )!;
      expect(ev.currentLabel, '0.0 EV');
      expect(ev.options, hasLength(31));

      final wb = PropertyControl.describe(props, DevicePropCode.whiteBalance)!;
      expect(wb.currentLabel, 'AWB');
      expect(wb.options, hasLength(15));

      final mode =
          PropertyControl.describe(props, DevicePropCode.exposureProgramMode)!;
      expect(mode.isWritable, isFalse);
      expect(mode.writeBlockReason, contains('DispOnly'));

      final focusMode =
          PropertyControl.describe(props, DevicePropCode.focusMode)!;
      expect(focusMode.isWritable, isTrue);
      expect(focusMode.currentLabel, 'AF-C');

      final focusArea =
          PropertyControl.describe(props, DevicePropCode.focusArea)!;
      expect(focusArea.currentLabel, 'Track: Wide');

      expect(
        PropertyControl.describe(props, 0xD2FF),
        isNull,
      );
    });

    test('validates capability, enum membership and range step', () async {
      final golden = DevicePropertySet.decode(
        Uint8List.fromList(
          File('test/fixtures/a7c_2.03_properties.bin').readAsBytesSync(),
        ),
      );
      final camera = FakeCamera(
        propertyDatasetBytes: DevicePropertyCodec.encode(golden.records),
        incrementalPropertyDatasetBytes: DevicePropertyCodec.encode(
          golden.records,
        ),
      );
      final session = await _connect(camera);
      final editor = PropertyEditor(session);

      expect(
        editor.validate(DevicePropCode.exposureProgramMode, 1),
        contains('DispOnly'),
      );
      expect(
        editor.validate(DevicePropCode.fNumber, 330),
        contains('可选值'),
      );
      expect(
        editor.validate(DevicePropCode.fNumber, 400),
        isNull,
      );
      expect(
        editor.validate(0xD2FF, 1),
        contains('未上报'),
      );

      final bad = await editor.write(DevicePropCode.fNumber, 330);
      expect(bad.ok, isFalse);
      expect(bad.message, contains('可选值'));
      expect(camera.propertyWrites, isEmpty);
      await session.close();

      // Range + step validation uses the synthetic dataset (0x5010 range).
      final synthetic = FakeCamera();
      final synthSession = await _connect(synthetic);
      final synthEditor = PropertyEditor(synthSession);
      expect(
        synthEditor.validate(DevicePropCode.exposureBiasCompensation, -35),
        contains('步进'),
      );
      expect(
        synthEditor.validate(DevicePropCode.exposureBiasCompensation, 400),
        contains('超出范围'),
      );
      expect(
        synthEditor.validate(DevicePropCode.exposureBiasCompensation, -10),
        isNull,
      );
      await synthSession.close();
    });

    test('write encodes u16 dataOut and confirms the refreshed value',
        () async {
      late FakeCamera camera;
      final initial = _encodeProps(FakeCamera.syntheticProperties());
      camera = FakeCamera(
        propertyDatasetBytes: initial,
        incrementalPropertyDatasetBytes: initial,
        onPropertyWrite: (code, data) {
          if (code != DevicePropCode.isoSensitivity) return;
          final value = DevicePropertyCodec.decodeSingleValue(
            data,
            PropertyDataType.uint16,
          );
          final records = FakeCamera.syntheticProperties().map((record) {
            if (record.code != code) return record;
            return DevicePropertyRecord(
              code: record.code,
              dataType: record.dataType,
              getSet: record.getSet,
              isEnable: record.isEnable,
              defaultValue: record.defaultValue,
              currentValue: value,
              formFlag: record.formFlag,
              form: record.form,
            );
          }).toList();
          final updated = _encodeProps(records);
          camera.propertyDatasetBytes = updated;
          camera.incrementalPropertyDatasetBytes = updated;
        },
      );
      final session = await _connect(camera);
      final editor = PropertyEditor(
        session,
        pollInterval: const Duration(milliseconds: 5),
      );

      final result = await editor.write(
        DevicePropCode.isoSensitivity,
        400,
        confirmTimeout: const Duration(milliseconds: 300),
      );

      expect(result.ok, isTrue);
      expect(result.confirmed, isTrue);
      expect(result.responseCode, ResponseCode.ok);
      expect(result.currentValue, 400);
      expect(camera.propertyWrites, hasLength(1));
      expect(camera.propertyWrites.single.code, DevicePropCode.isoSensitivity);
      expect(camera.propertyWrites.single.data, <int>[0x90, 0x01]);
      await session.close();
    });

    test('write reports camera rejection and skips confirmation', () async {
      final initial = _encodeProps(FakeCamera.syntheticProperties());
      final camera = FakeCamera(
        propertyDatasetBytes: initial,
        incrementalPropertyDatasetBytes: initial,
        propertyWriteRejections: <int, int>{
          DevicePropCode.isoSensitivity: 0xA803,
        },
      );
      final session = await _connect(camera);
      final editor = PropertyEditor(session);

      final result = await editor.write(DevicePropCode.isoSensitivity, 400);

      expect(result.ok, isFalse);
      expect(result.confirmed, isFalse);
      expect(result.responseCode, 0xA803);
      expect(result.hint, contains('InvalidObjectPropValue'));
      await session.close();
    });

    test('accepted write without refreshed value returns ok but unconfirmed',
        () async {
      final initial = _encodeProps(FakeCamera.syntheticProperties());
      final camera = FakeCamera(
        propertyDatasetBytes: initial,
        incrementalPropertyDatasetBytes: initial,
      );
      final session = await _connect(camera);
      final editor = PropertyEditor(
        session,
        pollInterval: const Duration(milliseconds: 5),
      );

      final result = await editor.write(
        DevicePropCode.isoSensitivity,
        400,
        confirmTimeout: const Duration(milliseconds: 40),
      );

      expect(result.ok, isTrue);
      expect(result.confirmed, isFalse);
      expect(result.message, contains('等待超时'));
      expect(result.hint, contains('未在'));
      await session.close();
    });
  });

  group('CameraSession.setProperty / getPartialObject', () {
    test('setProperty rejects missing or non-writable properties', () async {
      final camera = FakeCamera();
      final session = await _connect(camera);

      await expectLater(
        session.setProperty(0xD2FF, 1),
        throwsA(
          isA<SessionException>()
              .having((e) => e.stage, 'stage', 'SDIO_SetExtDevicePropValue')
              .having((e) => e.message, 'message', contains('未上报')),
        ),
      );
      await expectLater(
        session.setProperty(DevicePropCode.liveViewUrl, 'x'),
        throwsA(
          isA<SessionException>()
              .having((e) => e.message, 'message', contains('只读')),
        ),
      );
      expect(camera.propertyWrites, isEmpty);
      await session.close();
    });
  });
}
