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
  Future<TransactionResult> freeObjectHandle() =>
      connection.session.freeObjectHandle();

  @override
  Future<TransactionResult> setContentsTransferMode({
    int mode = 0,
    int selectType = 2,
    int additionalInfo = 0,
  }) =>
      connection.session.setContentsTransferMode(
        mode: mode,
        selectType: selectType,
        additionalInfo: additionalInfo,
      );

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

/// Session mode used by [socketSessionOpener] unless explicitly overridden.
/// A7C 2.03 real-device baseline is plain `OpenSession(1)` (D41).
const SessionMode kDefaultSocketSessionMode = SessionMode.ptp;

/// Default [SessionOpener] using the protocol package's [Pairing] +
/// [SocketTransport]. Keeps the session open until [LiveViewController.close].
///
/// Uses the A7C 2.03 real-device baseline `OpenSession (0x1002, [1])` by
/// default (see `G:\git\sony-camera-protocol\docs\02-handshake-and-session.md`
/// §4.1). `SessionMode.remoteControl` (`SDIO_OpenSession(1,0)`) is kept as an
/// explicit option for controlled experiments; when selected and rejected, it
/// falls back to `SessionMode.ptp`.
Future<LiveSession> socketSessionOpener(
  String host,
  int port,
  GuidStore guidStore,
  void Function(String line) onLog, {
  SessionMode mode = kDefaultSocketSessionMode,
}) async {
  Future<PairingConnection> open(SessionMode selected) => Pairing(
        store: guidStore,
        openCommand: () => SocketTransport(host, port),
        openEvent: () => SocketTransport(host, port),
        friendlyName: '50ni-image',
        timeout: const Duration(seconds: 5),
        mode: selected,
        onLog: onLog,
      ).connect();

  try {
    final connection = await open(mode);
    onLog('取景会话模式：${mode.name}');
    return PairingLiveSession(connection);
  } on SessionException catch (e) {
    if (mode != SessionMode.remoteControl) rethrow;
    onLog('取景会话 remoteControl 建立失败（${e.message}），回退 ptp');
    final connection = await open(SessionMode.ptp);
    return PairingLiveSession(connection);
  }
}

/// Coordinates M3 LiveView polling and status updates on a persistent session.
class LiveViewController extends ChangeNotifier {
  LiveViewController({
    SessionOpener? sessionOpener,
    GuidStore? guidStore,
    this.frameInterval = const Duration(milliseconds: 66),
    this.transientBackoff = const Duration(milliseconds: 200),
    this.maxConsecutiveErrors = 15,
    this.keepAliveInterval = const Duration(milliseconds: 3500),
  })  : sessionOpener = sessionOpener ?? socketSessionOpener,
        guidStore = guidStore ?? const CameraPlatformGuidStore();

  final SessionOpener sessionOpener;
  final GuidStore guidStore;
  final Duration frameInterval;
  final Duration transientBackoff;
  final int maxConsecutiveErrors;

  /// Camera-side keep-alive: Sony bodies end the Wi-Fi session after a period
  /// of inactivity. SonyCompanion's idle polling (3.5s) and the official
  /// LiveView stream both keep the PTP session busy; we refresh the property
  /// table on the same cadence so the body never sees an idle link.
  final Duration keepAliveInterval;

  LiveSession? _session;
  LiveViewPoller? _poller;
  StreamSubscription<CameraEvent>? _eventSub;
  String? _host;
  int _port = 15740;
  Timer? _recoveryTimer;
  Timer? _keepAliveTimer;
  bool? _alwaysConnected;
  int _recoveryAttempts = 0;
  bool _disposed = false;
  bool _refreshScheduled = false;
  bool _refreshAgain = false;
  bool _exclusive = false;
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

  /// `0xD296 WiFi Power OFF Enable Status`: `true` = 机身「常时连接」开启
  /// (DISABLE, 禁止 Wi-Fi 断电), `false` = 允许断电, `null` = 相机未上报。
  /// The official app only reads this property (it gates its own 0xD2E8
  /// power-off command); it is a body menu setting, not an app-side switch.
  bool? get alwaysConnected => _alwaysConnected;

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
    _host = host;
    _port = port;
    _notify();
    try {
      final session = await sessionOpener(host, port, guidStore, _log);
      _session = session;
      _status = CameraStatus.fromProperties(session.properties);
      _eventSub = session.events.listen(_onEvent);
      _poller = _createPoller(session);
      _poller!.start();
      _startKeepAlive();
      _recoveryAttempts = 0;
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
  ///
  /// When [exclusive] is true (capture / recording control in flight), the
  /// keep-alive and event-driven property refreshes are also suspended so the
  /// single PTP command channel is not shared with the shutter sequence.
  Future<void> pause({bool exclusive = false}) async {
    _exclusive = exclusive || _exclusive;
    await _poller?.stop();
    _notify();
  }

  /// Resumes polling when the app returns to foreground (M3-3: 不黑屏).
  Future<void> resume() async {
    _exclusive = false;
    if (_session == null) return;
    _poller ??= _createPoller(_session!);
    _error = null;
    _poller!.start();
    // Events that arrived during the exclusive window were deferred; replay
    // one property refresh now that the command channel is free again.
    if (_refreshAgain) unawaited(_runRefresh());
    _notify();
  }

  /// Pauses frame polling while [action] runs (e.g. shutter/recording control
  /// transactions share the same command channel with `GetObject`).
  Future<T> runWithPollingPaused<T>(Future<T> Function() action) async {
    await pause(exclusive: true);
    try {
      return await action();
    } finally {
      await resume();
    }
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
      // Official LiveViewStream only requests frames while LiveViewStatus is
      // enabled; avoid hammering GetObject when the camera is busy/unavailable.
      shouldFetch: () {
        final status = session.properties.intValue(DevicePropCode.liveViewStatus);
        return status == null || status == 1;
      },
      // A7C returns AccessDenied (0x200f) while writing/processing and may
      // let one GetObject time out; back off instead of killing LiveView and
      // flooding the single command channel that shutter controls also use.
      isTransientError: (e) {
        if (e is SessionException &&
            (e.code == 0x200f || e.code == 0x2017 || e.code == 0x2004)) {
          return true;
        }
        if (e is TransactionException &&
            (e.kind == TransactionErrorKind.timeout ||
                e.code == 0x200f ||
                e.code == 0x2004)) {
          return true;
        }
        return false;
      },
      interval: frameInterval,
      transientBackoff: transientBackoff,
      maxConsecutiveErrors: maxConsecutiveErrors,
      onLog: _log,
      onFatal: (e) {
        _error = '取景轮询已停止：$e';
        _log('取景中断，等待相机网络恢复后自动重建会话');
        _notify();
        _scheduleRecovery();
      },
    );
  }

  /// Reopens the PTP session after the camera Wi-Fi is torn down by the
  /// framework and later re-acquired by the native side. Backs off so a dead
  /// link does not spam socket connects (each of which has its own timeout).
  void _scheduleRecovery() {
    if (_disposed || _recoveryTimer != null) return;
    final host = _host;
    if (host == null) return;
    final shift = _recoveryAttempts > 4 ? 4 : _recoveryAttempts;
    _recoveryAttempts++;
    final delay = Duration(milliseconds: 500 * (1 << shift));
    _recoveryTimer = Timer(delay, () async {
      _recoveryTimer = null;
      if (_disposed) return;
      await reconnect(host: host, port: _port);
      if (_disposed) return;
      if (isLive) {
        _recoveryAttempts = 0;
      } else {
        _scheduleRecovery();
      }
    });
  }

  void _cancelRecovery() {
    _recoveryTimer?.cancel();
    _recoveryTimer = null;
  }

  void _startKeepAlive() {
    _cancelKeepAlive();
    if (keepAliveInterval <= Duration.zero) return;
    _keepAliveTimer = Timer.periodic(keepAliveInterval, (_) {
      unawaited(_keepAliveTick());
    });
  }

  void _cancelKeepAlive() {
    _keepAliveTimer?.cancel();
    _keepAliveTimer = null;
  }

  /// One keep-alive beat: a real PTP transaction (`SDIO_GetAllExtDevicePropInfo`)
  /// plus a read of the body's "always connected" setting. Failures are
  /// deliberately non-fatal; the frame poller owns session-liveness decisions.
  Future<void> _keepAliveTick() async {
    // Shutter / recording controls own the single command channel while a
    // capture is in flight; a 0x9209 full dump here would queue between S1
    // and S2 or stall the shot-confirmation probes.
    if (_disposed || _exclusive || _session == null) return;
    await _runRefresh();
    final session = _session;
    if (session == null) return;
    final value =
        session.properties.intValue(DevicePropCode.wifiPowerOffEnableStatus);
    final next = switch (value) {
      0 => true, // DISABLE: 机身「常时连接」开启
      1 => false, // ENABLE: 允许 Wi-Fi 断电
      _ => null,
    };
    if (next == _alwaysConnected) return;
    _alwaysConnected = next;
    if (next == false) {
      _log('相机机身「常时连接」未开启：建议在机身菜单开启，避免热点自动关闭');
    } else if (next == true) {
      _log('相机机身「常时连接」已开启');
    }
    _notify();
  }

  Future<void> close() async {
    _cancelRecovery();
    _cancelKeepAlive();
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
    if (_exclusive) {
      // Defer the event-driven 0x9209 refresh until capture releases the
      // command channel; resume() replays one pass for the whole burst.
      _refreshAgain = true;
      return;
    }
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

  /// Appends a diagnostic line from another controller (e.g. `[cap]` capture
  /// logs) to the shared in-memory log so it survives ROM-suppressed stdout.
  void addLog(String line) => _log(line);

  void _log(String line) {
    _logs.add(line);
    if (_logs.length > 400) _logs.removeRange(0, _logs.length - 400);
    // Keep on-device diagnostics visible in `adb logcat` for the high-level
    // lines only; per-frame transaction logs would flood the log buffer.
    if (line.startsWith('取景') ||
        line.contains('忽略迟到') ||
        line.contains('响应 tid 不匹配')) {
      debugPrint('[live] $line');
    }
  }

  void _notify() {
    if (!hasListeners) return;
    notifyListeners();
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _cancelRecovery();
    _cancelKeepAlive();
    await close();
    super.dispose();
  }
}
