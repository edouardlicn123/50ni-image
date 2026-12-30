import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:protocol/protocol.dart';

import '../services/guid_store.dart';

/// Session surface needed by LiveView (M3) and capture controls (M4).
///
/// Extends the protocol package's narrow [CaptureSession] so the capture
/// controllers can run directly on a [LiveSession] (and tests can fake it).
abstract class LiveSession implements CaptureSession {
  Future<TransactionResult> getObject(int handle);
  Future<void> close();
}

/// Adapts a persistent [PairingConnection] to [LiveSession].
class PairingLiveSession implements LiveSession {
  PairingLiveSession(this.connection);

  final PairingConnection connection;

  @override
  Stream<CameraEvent> get events => connection.session.events;

  @override
  DevicePropertySet get properties => connection.session.properties;

  @override
  Future<TransactionResult> getObject(int handle) =>
      connection.session.getObject(handle);

  @override
  Future<int> refreshProperties({bool changesOnly = true}) =>
      connection.session.refreshProperties(changesOnly: changesOnly);

  @override
  Future<TransactionResult> controlDevice(
    int controlCode,
    int value, {
    int width = 2,
    String? label,
  }) =>
      connection.session.controlDevice(
        controlCode,
        value,
        width: width,
        label: label,
      );

  @override
  Future<TransactionResult> setProperty(int code, Object value) =>
      connection.session.setProperty(code, value);

  @override
  Future<PtpObjectInfo> getObjectInfo(int handle) =>
      connection.session.getObjectInfo(handle);

  @override
  Future<TransactionResult> getPartialObject(
          int handle, int offset, int size) =>
      connection.session.getPartialObject(handle, offset, size);

  @override
  Future<void> close() => connection.close();
}

/// Opens a persistent camera session for LiveView. Injectable for tests.
typedef SessionOpener = Future<LiveSession> Function(
  String host,
  int port,
  GuidStore guidStore,
  void Function(String line) onLog,
);

/// Default [SessionOpener] using the protocol package's [Pairing] +
/// [SocketTransport]. Keeps the session open until [LiveViewController.close].
Future<LiveSession> socketSessionOpener(
  String host,
  int port,
  GuidStore guidStore,
  void Function(String line) onLog,
) async {
  final connection = await Pairing(
    store: guidStore,
    openCommand: () => SocketTransport(host, port),
    openEvent: () => SocketTransport(host, port),
    friendlyName: '50ni-image',
    timeout: const Duration(seconds: 5),
    onLog: onLog,
  ).connect();
  return PairingLiveSession(connection);
}

/// Coordinates M3 LiveView polling and status updates on a persistent session.
class LiveViewController extends ChangeNotifier {
  LiveViewController({
    SessionOpener? sessionOpener,
    GuidStore? guidStore,
    this.frameInterval = const Duration(milliseconds: 33),
    this.maxConsecutiveErrors = 15,
  })  : sessionOpener = sessionOpener ?? socketSessionOpener,
        guidStore = guidStore ?? const CameraPlatformGuidStore();

  final SessionOpener sessionOpener;
  final GuidStore guidStore;
  final Duration frameInterval;
  final int maxConsecutiveErrors;

  LiveSession? _session;
  LiveViewPoller? _poller;
  StreamSubscription<CameraEvent>? _eventSub;
  bool _refreshScheduled = false;
  bool _refreshAgain = false;
  bool _starting = false;
  String? _error;
  CameraStatus _status = const CameraStatus();
  final List<String> _logs = <String>[];

  bool get isStarting => _starting;

  /// Underlying session while connected; shared with the capture controllers.
  LiveSession? get session => _session;
  bool get isLive => _poller?.isRunning ?? false;
  bool get isConnected => _session != null;
  String? get error => _error;
  CameraStatus get status => _status;
  List<String> get logs => List<String>.unmodifiable(_logs);

  /// Latest decoded JPEG frames; broadcasts only while a listener exists.
  Stream<LiveViewFrame> get frames =>
      _poller?.frames ?? const Stream<LiveViewFrame>.empty();

  /// Opens a persistent session at [host]:[port] and starts the frame poller.
  Future<void> open({
    required String host,
    int port = 15740,
  }) async {
    if (_starting || _session != null) return;
    _starting = true;
    _error = null;
    _notify();
    try {
      final session = await sessionOpener(host, port, guidStore, _log);
      _session = session;
      _status = CameraStatus.fromProperties(session.properties);
      _eventSub = session.events.listen(_onEvent);
      _poller = _createPoller(session);
      _poller!.start();
      _log(
          '取景已启动：GetObject(0xFFFFC002) 每 ${frameInterval.inMilliseconds}ms 轮询');
    } catch (e) {
      _error = '$e';
      _log('取景会话失败：$e');
      await close();
    } finally {
      _starting = false;
      _notify();
    }
  }

  /// Tears down any existing session and opens a fresh one (toolbar button).
  Future<void> reconnect({
    required String host,
    int port = 15740,
  }) async {
    await close();
    await open(host: host, port: port);
  }

  /// Refreshes properties and rebuilds [status] once (used after M4 writes).
  Future<void> refreshStatus() => _runRefresh();

  /// Pauses polling when the app goes to background (M3-3).
  Future<void> pause() async {
    await _poller?.stop();
    _notify();
  }

  /// Resumes polling when the app returns to foreground (M3-3: 不黑屏).
  Future<void> resume() async {
    if (_session == null) return;
    _poller ??= _createPoller(_session!);
    _error = null;
    _poller!.start();
    _notify();
  }

  LiveViewPoller _createPoller(LiveSession session) {
    return LiveViewPoller(
      fetchPayload: () async {
        final result = await session.getObject(liveViewObjectHandle);
        if (!result.isOk) {
          throw SessionException(
            'GetObject',
            '${result.responseName} (0x${result.responseCode.toRadixString(16)})',
            code: result.responseCode,
          );
        }
        return result.data;
      },
      interval: frameInterval,
      maxConsecutiveErrors: maxConsecutiveErrors,
      onLog: _log,
      onFatal: (e) {
        _error = '取景轮询已停止：$e';
        _notify();
      },
    );
  }

  Future<void> close() async {
    final poller = _poller;
    _poller = null;
    await poller?.dispose();
    await _eventSub?.cancel();
    _eventSub = null;
    final session = _session;
    _session = null;
    if (session != null) {
      try {
        await session.close();
      } catch (e) {
        _log('关闭取景会话失败（已忽略）：$e');
      }
    }
    _notify();
  }

  void _onEvent(CameraEvent event) {
    if (event.code != 0xC203 && event.code != 0x4006) return;
    if (_refreshScheduled) {
      // A refresh is already pending/in flight: run one more pass after it so
      // a burst of events costs at most two property fetches.
      _refreshAgain = true;
      return;
    }
    _refreshScheduled = true;
    Future<void>.microtask(_runRefresh);
  }

  Future<void> _runRefresh() async {
    try {
      do {
        _refreshAgain = false;
        final session = _session;
        if (session == null) return;
        await session.refreshProperties();
        _status = CameraStatus.fromProperties(session.properties);
        _notify();
      } while (_refreshAgain && _session != null);
    } catch (e) {
      _log('属性刷新失败（已忽略）：$e');
    } finally {
      _refreshScheduled = false;
      _refreshAgain = false;
    }
  }

  void _log(String line) {
    _logs.add(line);
    if (_logs.length > 400) _logs.removeRange(0, _logs.length - 400);
    // Keep on-device diagnostics visible in `adb logcat` for the high-level
    // lines only; per-frame transaction logs would flood the log buffer.
    if (line.startsWith('取景')) debugPrint('[live] $line');
  }

  void _notify() {
    if (!hasListeners) return;
    notifyListeners();
  }

  @override
  Future<void> dispose() async {
    await close();
    super.dispose();
  }
}
