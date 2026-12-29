import 'dart:async';
import 'dart:typed_data';

import '../event/event_channel.dart';
import '../packet/device_info.dart';
import '../packet/frame.dart';
import '../packet/packets.dart';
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
  });

  final InitCommandAck ack;

  /// Raw DataIn payload of `SDIO_GetExtDeviceInfo(300)` (260 B on A7C 2.03).
  final Uint8List extDeviceInfo;

  final SessionMode mode;

  /// Parsed `GetDeviceInfo` dataset when that optional step succeeded.
  final DeviceInfo? deviceInfo;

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
class CameraSession {
  CameraSession({
    required this.openCommand,
    required this.openEvent,
    Uint8List? guid,
    this.friendlyName = '50ni-image',
    this.timeout = const Duration(seconds: 5),
    this.mode = SessionMode.ptp,
    this.fetchDeviceInfo = true,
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

  final void Function(String line)? onLog;

  final StreamController<SessionState> _stateController =
      StreamController<SessionState>.broadcast();
  final StreamController<CameraEvent> _eventController =
      StreamController<CameraEvent>.broadcast();

  SessionState _state = SessionState.disconnected;
  SessionInfo? _info;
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
  Stream<CameraEvent> get events => _eventController.stream;

  /// Ready-session details, `null` until [connect] succeeds.
  SessionInfo? get info => _info;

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

    return SessionInfo(
      ack: ack,
      extDeviceInfo: ext.data,
      mode: mode,
      deviceInfo: deviceInfo,
    );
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
