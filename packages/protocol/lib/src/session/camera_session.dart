import 'dart:async';
import 'dart:typed_data';

import '../capture/capture_session.dart';
import '../event/event_channel.dart';
import '../packet/device_info.dart';
import '../packet/frame.dart';
import '../packet/object_info.dart';
import '../packet/packets.dart';
import '../sdio/property_codec.dart';
import '../transaction/transaction_engine.dart';
import 'handshake.dart';

/// Lifecycle states of a [CameraSession].
enum SessionState {
  disconnected,
  connecting,
  handshaking,
  initializing,
  ready,
  closing,
  closed,
  failed,
}

/// Which first session request the camera expects
/// (see `docs/spec/02-handshake-and-initialization.md` §3.1).
enum SessionMode {
  /// Standard PTP: `OpenSession (0x1002)` with `[1]`.
  ptp,

  /// Sony remote-control MTP session: `SDIO_OpenSession (0x9210)` `[1, 0]`.
  remoteControl,

  /// Sony content-transfer MTP session: `SDIO_OpenSession (0x9210)` `[1, 1]`.
  contentsTransfer,
}

/// A session that failed at [stage]; [message] is user-presentable (zh).
class SessionException implements Exception {
  SessionException(this.stage, this.message, {this.code, this.cause});

  final String stage;
  final String message;

  /// PTP response code when the failure came from a camera rejection.
  final int? code;
  final Object? cause;

  @override
  String toString() => '$stage：$message';
}

/// Snapshot of a ready session.
class SessionInfo {
  const SessionInfo({
    required this.ack,
    required this.extDeviceInfo,
    required this.mode,
    this.deviceInfo,
    required this.properties,
  });

  final InitCommandAck ack;

  /// Raw DataIn payload of `SDIO_GetExtDeviceInfo(300)` (260 B on A7C 2.03).
  final Uint8List extDeviceInfo;

  final SessionMode mode;

  /// Parsed `GetDeviceInfo` dataset when that optional step succeeded.
  final DeviceInfo? deviceInfo;

  /// Current device property table (empty when fetching failed or was
  /// disabled). Shared with [CameraSession.properties] and updated by
  /// [CameraSession.refreshProperties].
  final DevicePropertySet properties;

  String get cameraName => ack.friendlyName;
  int get connectionNumber => ack.connectionNumber;
}

/// Camera session state machine (M1-3 + M1-4).
///
/// [connect] runs:
/// 1. PTP/IP handshake ([Handshake]) on the command + event links;
/// 2. the Sony init state machine: first session request ([mode]), then
///    `SDIO_Connect(1)` → `SDIO_Connect(2)` → `SDIO_GetExtDeviceInfo(300)` →
///    `SDIO_Connect(3)`;
/// 3. optional `GetDeviceInfo` (non-fatal, logged and skipped on failure).
///
/// The event channel keeps running after [connect] and decoded events are
/// delivered on [events]. [close] sends `CloseSession` (best effort) and
/// closes both links.
class CameraSession implements CaptureSession {
  CameraSession({
    required this.openCommand,
    required this.openEvent,
    Uint8List? guid,
    this.friendlyName = '50ni-image',
    this.timeout = const Duration(seconds: 5),
    this.mode = SessionMode.ptp,
    this.fetchDeviceInfo = true,
    this.fetchProperties = true,
    this.onLog,
  }) : guid = guid ?? generateGuid();

  final TransportFactory openCommand;
  final TransportFactory openEvent;
  final Uint8List guid;
  final String friendlyName;
  final Duration timeout;
  final SessionMode mode;

  /// Whether `connect` also runs `GetDeviceInfo` after SDIO init.
  final bool fetchDeviceInfo;

  /// Whether `connect` also runs `SDIO_GetAllExtDevicePropInfo [0]`.
  final bool fetchProperties;

  final void Function(String line)? onLog;

  final StreamController<SessionState> _stateController =
      StreamController<SessionState>.broadcast();
  final StreamController<CameraEvent> _eventController =
      StreamController<CameraEvent>.broadcast();

  SessionState _state = SessionState.disconnected;
  SessionInfo? _info;
  DevicePropertySet _properties = DevicePropertySet();
  TransactionEngine? _command;
  EventChannel? _events;
  StreamSubscription<CameraEvent>? _eventSub;
  bool _sessionOpened = false;
  bool _handshakeStarted = false;
  String _stage = '连接命令通道';

  /// Current lifecycle state.
  SessionState get state => _state;

  /// State transitions, in order.
  Stream<SessionState> get states => _stateController.stream;

  /// Decoded events from the camera (broadcast).
  @override
  Stream<CameraEvent> get events => _eventController.stream;

  /// Ready-session details, `null` until [connect] succeeds.
  SessionInfo? get info => _info;

  /// Device properties loaded during init / [refreshProperties].
  @override
  DevicePropertySet get properties => _properties;

  String get cameraName => _info?.cameraName ?? '';

  bool get isReady => _state == SessionState.ready;

  /// Runs handshake and initialization. Throws [InitFailException] when the
  /// camera rejects the GUID, or [SessionException] at the failing [stage].
  Future<SessionInfo> connect() async {
    if (_handshakeStarted) {
      throw StateError('CameraSession.connect() called twice');
    }
    _handshakeStarted = true;
    _setState(SessionState.connecting);
    try {
      _setState(SessionState.handshaking);
      final handshake = Handshake(
        openCommand: openCommand,
        openEvent: openEvent,
        guid: guid,
        friendlyName: friendlyName,
        timeout: timeout,
        onLog: onLog,
      );
      final result = await handshake.run();
      _command = result.command;
      _events = result.events;
      _eventSub = _events!.events.listen(
        _eventController.add,
        onError: (Object error) {
          _log('事件通道错误：$error');
        },
      );

      _setState(SessionState.initializing);
      final ready = await _initialize(result.ack);
      _info = ready;
      _setState(SessionState.ready);
      return ready;
    } on InitFailException {
      await _release(closeSession: false);
      _setState(SessionState.failed);
      rethrow;
    } on HandshakeException catch (e) {
      await _release(closeSession: false);
      _setState(SessionState.failed);
      throw SessionException(e.stage, e.message, cause: e);
    } on SessionException {
      await _release(closeSession: false);
      _setState(SessionState.failed);
      rethrow;
    } catch (e) {
      await _release(closeSession: false);
      _setState(SessionState.failed);
      throw SessionException(_stage, '$e', cause: e);
    }
  }

  Future<SessionInfo> _initialize(InitCommandAck ack) async {
    switch (mode) {
      case SessionMode.ptp:
        await _tx(
          stage: 'OpenSession',
          label: 'OpenSession(1)',
          opCode: OperationCode.openSession,
          params: const <int>[1],
        );
      case SessionMode.remoteControl:
        await _tx(
          stage: 'SDIO_OpenSession',
          label: 'SDIO_OpenSession(1,0)',
          opCode: SdioOperationCode.sdioOpenSession,
          params: const <int>[1, 0],
        );
      case SessionMode.contentsTransfer:
        await _tx(
          stage: 'SDIO_OpenSession',
          label: 'SDIO_OpenSession(1,1)',
          opCode: SdioOperationCode.sdioOpenSession,
          params: const <int>[1, 1],
        );
    }
    _sessionOpened = true;

    for (final phase in const <int>[1, 2]) {
      await _tx(
        stage: 'SDIO_Connect $phase',
        label: 'SDIO_Connect($phase,0,0)',
        opCode: SdioOperationCode.sdioConnect,
        params: <int>[phase, 0, 0],
      );
    }

    final ext = await _tx(
      stage: 'SDIO_GetExtDeviceInfo',
      label: 'SDIO_GetExtDeviceInfo(300)',
      opCode: SdioOperationCode.sdioGetExtDeviceInfo,
      params: const <int>[300],
    );
    _log('SDIO_GetExtDeviceInfo 返回 ${ext.data.length}B');

    await _tx(
      stage: 'SDIO_Connect 3',
      label: 'SDIO_Connect(3,0,0)',
      opCode: SdioOperationCode.sdioConnect,
      params: const <int>[3, 0, 0],
    );

    DeviceInfo? deviceInfo;
    if (fetchDeviceInfo) {
      try {
        final res = await _tx(
          stage: 'GetDeviceInfo',
          label: 'GetDeviceInfo(0x1001)',
          opCode: OperationCode.getDeviceInfo,
          idempotent: true,
        );
        deviceInfo = DeviceInfo.decode(res.data);
        _log('设备信息：${deviceInfo.manufacturer} ${deviceInfo.model} '
            '固件=${deviceInfo.deviceVersion} '
            '操作=${deviceInfo.operationsSupported.length} '
            '事件=${deviceInfo.eventsSupported.length} '
            '属性=${deviceInfo.devicePropertiesSupported.length}');
      } on SessionException catch (e) {
        _log('GetDeviceInfo 失败（已忽略）：${e.message}');
      } on ProtocolFormatException catch (e) {
        _log('GetDeviceInfo 解析失败（已忽略）：${e.message}');
      }
    }

    if (fetchProperties) {
      await _loadProperties();
    }

    return SessionInfo(
      ack: ack,
      extDeviceInfo: ext.data,
      mode: mode,
      deviceInfo: deviceInfo,
      properties: _properties,
    );
  }

  Future<void> _loadProperties() async {
    try {
      final result = await _tx(
        stage: 'SDIO_GetAllExtDevicePropInfo',
        label: 'SDIO_GetAllExtDevicePropInfo(0)',
        opCode: SdioOperationCode.sdioGetAllExtDevicePropInfo,
        params: const <int>[0],
        idempotent: true,
      );
      _properties = DevicePropertySet(DevicePropertyCodec.decode(result.data));
      _log('属性表：${_properties.length} 项'
          '（可写 ${_properties.writableCount}，DataIn ${result.data.length}B）');
    } on SessionException catch (e) {
      _log('SDIO_GetAllExtDevicePropInfo 失败（已忽略）：${e.message}');
    } on ProtocolFormatException catch (e) {
      _log('SDIO_GetAllExtDevicePropInfo 解析失败（已忽略）：${e.message}');
    }
  }

  /// Sends one raw transaction on the command channel and returns the camera
  /// response as-is, including non-OK response codes. Used for diagnostics,
  /// capability probing and features not yet wrapped by typed helpers.
  Future<TransactionResult> executeRaw({
    required int opCode,
    List<int> params = const <int>[],
    Uint8List? dataOut,
    bool idempotent = false,
    String? label,
    Duration? timeout,
    void Function(int received, int? total)? onDataProgress,
  }) {
    if (_state != SessionState.ready) {
      throw SessionException(
        label ?? 'op=0x${opCode.toRadixString(16)}',
        '会话尚未就绪（${_state.name}）',
      );
    }
    final engine = _command;
    if (engine == null) {
      throw SessionException(
        label ?? 'op=0x${opCode.toRadixString(16)}',
        '会话未连接',
      );
    }
    return engine.execute(
      opCode: opCode,
      params: params,
      dataOut: dataOut,
      idempotent: idempotent,
      label: label,
      timeout: timeout,
      onDataProgress: onDataProgress,
    );
  }

  /// `GetStorageIDs (0x1004)`: storage ids reported by the camera.
  Future<List<int>> getStorageIds() async {
    final result = await executeRaw(
      opCode: OperationCode.getStorageIds,
      idempotent: true,
      label: 'GetStorageIDs(0x1004)',
    );
    _expectOk('GetStorageIDs', result);
    return _decodeIdList(result.data, 'storage ids');
  }

  /// `GetObjectHandles (0x1007)`: object handles in [storageId].
  ///
  /// [format] 0 = all formats; [association] 0 = all objects.
  Future<List<int>> getObjectHandles(
    int storageId, {
    int format = 0,
    int association = 0,
  }) async {
    final result = await executeRaw(
      opCode: OperationCode.getObjectHandles,
      params: <int>[storageId, format, association],
      idempotent: true,
      label: 'GetObjectHandles(0x1007,$storageId,$format,$association)',
    );
    _expectOk('GetObjectHandles', result);
    return _decodeIdList(result.data, 'object handles');
  }

  /// `GetObject (0x1009)`: raw DataIn for one object handle (e.g. the
  /// LiveView handle `0xFFFFC002`). Returns the transaction result as-is so
  /// callers can inspect non-OK responses.
  Future<TransactionResult> getObject(int handle) {
    return executeRaw(
      opCode: OperationCode.getObject,
      params: <int>[handle],
      idempotent: true,
      label: 'GetObject(0x1009,0x${handle.toRadixString(16)})',
    );
  }

  /// `GetObjectInfo (0x1008)`: metadata for one object handle.
  @override
  Future<PtpObjectInfo> getObjectInfo(int handle) async {
    final result = await executeRaw(
      opCode: OperationCode.getObjectInfo,
      params: <int>[handle],
      idempotent: true,
      label: 'GetObjectInfo(0x1008,$handle)',
    );
    _expectOk('GetObjectInfo', result);
    if (result.data.isEmpty) {
      // Sony answers `GetObjectInfo(0xFFFFC001)` with OK + no data while no
      // shot is waiting; treat it as a missing object rather than a parse error.
      throw SessionException('GetObjectInfo', '对象尚未生成（相机返回空数据）');
    }
    try {
      return PtpObjectInfo.decode(result.data);
    } on ProtocolFormatException catch (e) {
      throw SessionException('GetObjectInfo', '解析失败：${e.message}', cause: e);
    }
  }

  /// `SDIO_FreeObjectHandle (0x920C)`: releases the temporary PostView object
  /// handle so the camera can prepare the next shot's preview.
  @override
  Future<TransactionResult> freeObjectHandle() => executeRaw(
        opCode: SdioOperationCode.sdioFreeObjectHandle,
        params: const <int>[],
        label: 'SDIO_FreeObjectHandle(0x920C)',
      );

  /// `DeleteObject (0x100B)`: asks the camera to delete [handle].
  ///
  /// Returns the raw response so callers can distinguish `OK` from
  /// `OperationNotSupported (0x2005)` / `InvalidObjectHandle (0x2009)` etc.
  Future<TransactionResult> deleteObject(int handle) {
    return executeRaw(
      opCode: OperationCode.deleteObject,
      params: <int>[handle],
      label: 'DeleteObject(0x100B,$handle)',
    );
  }

  /// `SDIO_ControlDevice (0x9207)`: presses/releases virtual camera buttons
  /// (`ControlCode` + `ControlValue`, sent as a little-endian DataOut value).
  @override
  Future<TransactionResult> controlDevice(
    int controlCode,
    int value, {
    int width = 2,
    String? label,
  }) {
    final Uint8List data;
    if (width == 1) {
      data = Uint8List.fromList(<int>[value & 0xFF]);
    } else if (width == 2) {
      data = (ByteData(2)..setUint16(0, value, Endian.little))
          .buffer
          .asUint8List();
    } else if (width == 4) {
      data = (ByteData(4)..setUint32(0, value, Endian.little))
          .buffer
          .asUint8List();
    } else {
      throw ArgumentError.value(width, 'width', 'must be 1, 2 or 4');
    }
    return executeRaw(
      opCode: SdioOperationCode.sdioControlDevice,
      params: <int>[controlCode],
      dataOut: data,
      label: label ??
          'SDIO_ControlDevice(0x${controlCode.toRadixString(16)},$value)',
    );
  }

  /// `GetPartialObject (0x101B)`: reads [size] bytes at [offset] from
  /// [handle] (used for PostView `0xFFFFC001` previews and media download).
  ///
  /// Returns the raw response so callers can inspect non-OK codes.
  @override
  Future<TransactionResult> getPartialObject(
    int handle,
    int offset,
    int size,
  ) {
    return executeRaw(
      opCode: OperationCode.getPartialObject,
      params: <int>[handle, offset, size],
      idempotent: true,
      label: 'GetPartialObject(0x101B,0x${handle.toRadixString(16)},'
          '$offset,$size)',
    );
  }

  /// `SDIO_SetExtDevicePropValue (0x9205)`: writes [value] to extended device
  /// property [code].
  ///
  /// Validates the cached record's capability (`GetSet` + enable state, plus
  /// Range / Enumeration constraints) and encodes the DataOut value with the
  /// record's declared data type. Returns the raw response; control writes are
  /// never retried (see `docs/spec/04-operations.md` §4).
  @override
  Future<TransactionResult> setProperty(int code, Object value) async {
    if (_state != SessionState.ready) {
      throw SessionException(
        'SDIO_SetExtDevicePropValue',
        '会话尚未就绪（${_state.name}）',
      );
    }
    final record = _properties[code];
    if (record == null) {
      throw SessionException(
        'SDIO_SetExtDevicePropValue',
        '相机未上报属性 0x${code.toRadixString(16)}，无法写入',
      );
    }
    final reason = record.validateWrite(value);
    if (reason != null) {
      throw SessionException(
        'SDIO_SetExtDevicePropValue',
        '0x${code.toRadixString(16).padLeft(4, '0')}（${record.name}）：'
            '$reason',
      );
    }
    final Uint8List data;
    try {
      data = DevicePropertyCodec.encodeSingleValue(record.dataType, value);
    } on ProtocolFormatException catch (e) {
      throw SessionException(
        'SDIO_SetExtDevicePropValue',
        '编码 ${record.name} 失败：${e.message}',
        cause: e,
      );
    }
    return executeRaw(
      opCode: SdioOperationCode.sdioSetExtDevicePropValue,
      params: <int>[code],
      dataOut: data,
      idempotent: false,
      label: 'SDIO_SetExtDevicePropValue('
          '0x${code.toRadixString(16).padLeft(4, '0')}=$value)',
    );
  }

  /// `SDIO_SetContentsTransferMode (0x9212)`: switches the MTP content
  /// transfer mode on (`mode=1`) or off (`mode=0`).
  ///
  /// Content transfer mode makes the body show "importing images from the
  /// connected device" and disables the shutter release, so a shooting
  /// session must keep it off.
  @override
  Future<TransactionResult> setContentsTransferMode({
    int mode = 0,
    int selectType = 2,
    int additionalInfo = 0,
  }) {
    return executeRaw(
      opCode: SdioOperationCode.sdioSetContentsTransferMode,
      params: <int>[selectType, mode, additionalInfo],
      label: 'SDIO_SetContentsTransferMode($selectType,$mode,$additionalInfo)',
    );
  }

  void _expectOk(String stage, TransactionResult result) {
    if (!result.isOk) {
      throw SessionException(
        stage,
        '${result.responseName}（0x${result.responseCode.toRadixString(16)}）',
        code: result.responseCode,
      );
    }
  }

  List<int> _decodeIdList(Uint8List data, String what) {
    if (data.isEmpty) return const <int>[];
    try {
      return ByteReader(data).u32Array(what);
    } on ProtocolFormatException catch (e) {
      throw SessionException(what, '解析失败：${e.message}', cause: e);
    }
  }

  /// Re-reads properties: incremental (`[1]`, default, after `0xC203`) or full
  /// (`[0]`). Returns how many records were received and merged; the merged
  /// table is available on [properties]. Throws [SessionException] when the
  /// camera rejects the request or the payload is malformed.
  @override
  Future<int> refreshProperties({bool changesOnly = true}) async {
    if (_state != SessionState.ready) {
      throw SessionException('SDIO_GetAllExtDevicePropInfo', '会话尚未就绪');
    }
    final index = changesOnly ? 1 : 0;
    final result = await _tx(
      stage: 'SDIO_GetAllExtDevicePropInfo',
      label: 'SDIO_GetAllExtDevicePropInfo($index)',
      opCode: SdioOperationCode.sdioGetAllExtDevicePropInfo,
      params: <int>[index],
      idempotent: true,
    );
    final List<DevicePropertyRecord> updated;
    try {
      updated = DevicePropertyCodec.decode(result.data);
    } on ProtocolFormatException catch (e) {
      throw SessionException(
        'SDIO_GetAllExtDevicePropInfo',
        '属性数据集解析失败：${e.message}',
        cause: e,
      );
    }
    final count = _properties.merge(updated);
    _log('属性刷新：收到 $count 条，累计 ${_properties.length} 项');
    return count;
  }

  Future<TransactionResult> _tx({
    required String stage,
    required String label,
    required int opCode,
    List<int> params = const <int>[],
    bool idempotent = false,
  }) async {
    _stage = stage;
    final engine = _command;
    if (engine == null) {
      throw SessionException(stage, '会话未连接');
    }
    final TransactionResult result;
    try {
      result = await engine.execute(
        opCode: opCode,
        params: params,
        label: label,
        idempotent: idempotent,
      );
    } on TransactionException catch (e) {
      throw SessionException(stage, e.message, code: e.code, cause: e);
    }
    if (!result.isOk) {
      throw SessionException(
        stage,
        '$label 被拒：${result.responseName}',
        code: result.responseCode,
      );
    }
    return result;
  }

  /// Closes the session: best-effort `CloseSession`, then both links.
  Future<void> close() async {
    if (_state == SessionState.closed) return;
    if (_state != SessionState.disconnected && _state != SessionState.failed) {
      _setState(SessionState.closing);
    }
    final sendClose = _sessionOpened;
    _sessionOpened = false;
    await _release(closeSession: sendClose);
    _info = null;
    _setState(SessionState.closed);
    await _stateController.close();
  }

  Future<void> _release({required bool closeSession}) async {
    final engine = _command;
    if (closeSession && engine != null && engine.isOpen) {
      try {
        final res = await engine.execute(
          opCode: OperationCode.closeSession,
          label: 'CloseSession',
          timeout: const Duration(seconds: 2),
        );
        if (!res.isOk) {
          _log('CloseSession 返回 ${res.responseName}');
        }
      } catch (e) {
        _log('CloseSession 失败（已忽略）：$e');
      }
    }
    await _eventSub?.cancel();
    _eventSub = null;
    final events = _events;
    _events = null;
    await events?.close();
    _command = null;
    await engine?.close();
    _properties = DevicePropertySet();
    if (!_eventController.isClosed) await _eventController.close();
  }

  void _setState(SessionState next) {
    _state = next;
    if (!_stateController.isClosed) _stateController.add(next);
  }

  void _log(String line) {
    final sink = onLog;
    if (sink != null) sink(line);
  }
}
