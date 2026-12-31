import 'dart:async';
import 'dart:typed_data';

import 'live_view.dart';

/// Fetches one raw LiveView payload (typically
/// `CameraSession.getObject(liveViewObjectHandle)`).
typedef LiveViewFetcher = Future<Uint8List> Function();

/// Polls the camera's LiveView object with a minimum interval and delivers
/// only the latest decoded frame — a queue of length 1 (M3-1 / M3-3).
///
/// Stops after [maxConsecutiveErrors] consecutive fetch/parse errors and
/// exposes [lastError]. Call [dispose] to close the stream.
class LiveViewPoller {
  LiveViewPoller({
    required this.fetchPayload,
    this.shouldFetch,
    this.isTransientError,
    this.interval = const Duration(milliseconds: 33),
    this.transientBackoff = const Duration(milliseconds: 200),
    this.maxConsecutiveErrors = 15,
    DateTime Function()? clock,
    this.onLog,
    this.onFatal,
  })  : clock = clock ?? DateTime.now,
        _controller = StreamController<LiveViewFrame>.broadcast(sync: true);

  final LiveViewFetcher fetchPayload;

  /// Optional gate checked before each fetch (e.g. `0xD221 LiveViewStatus ==
  /// 1`). When it returns false, the poller waits [interval] without sending
  /// a request or consuming the consecutive-error budget.
  final bool Function()? shouldFetch;

  /// Identifies camera-busy / transient failures (e.g. `AccessDenied 0x200f`
  /// or a single timed-out frame). These back off without consuming the
  /// fatal consecutive-error budget, so a busy camera does not kill LiveView.
  final bool Function(Object error)? isTransientError;

  final Duration interval;
  final Duration transientBackoff;
  final int maxConsecutiveErrors;
  final DateTime Function() clock;
  final void Function(String line)? onLog;

  /// Called once when the poller stops after exhausting its error budget.
  final void Function(Object error)? onFatal;

  final StreamController<LiveViewFrame> _controller;
  LiveViewFrame? _pending;
  bool _pumping = false;
  bool _running = false;
  bool _loopActive = false;
  int _consecutiveErrors = 0;
  int _frames = 0;
  Object? _lastError;
  Timer? _delayTimer;
  Completer<void>? _sleepCompleter;

  /// Decoded frames; a broadcast stream so that no frames are buffered when
  /// the UI is not listening (M3-3).
  Stream<LiveViewFrame> get frames => _controller.stream;

  bool get isRunning => _running;
  int get frameCount => _frames;
  int get consecutiveErrors => _consecutiveErrors;
  int get pendingCount => _pending == null ? 0 : 1;
  Object? get lastError => _lastError;

  /// Starts the polling loop (idempotent).
  void start() {
    if (_running) return;
    if (_controller.isClosed) throw StateError('LiveViewPoller is disposed');
    _running = true;
    _consecutiveErrors = 0;
    _lastError = null;
    // A paused loop may still be waiting out its interval; reuse it instead
    // of spawning a second concurrent loop.
    if (_loopActive) return;
    _loopActive = true;
    unawaited(_loop());
  }

  /// Requests the loop to stop after the current fetch and cancels the
  /// inter-frame delay timer (keeps background/foreground pause cheap).
  Future<void> stop() async {
    _running = false;
    _pending = null;
    _cancelDelay();
  }

  Future<void> dispose() async {
    await stop();
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }

  Future<void> _loop() async {
    try {
      while (_running) {
        final started = clock();
        if (shouldFetch != null && !shouldFetch!()) {
          final wait = interval - clock().difference(started);
          if (wait > Duration.zero) await _delay(wait);
          continue;
        }
        try {
          final payload = await fetchPayload();
          if (!_running) break;
          final frame = extractLiveViewFrame(payload, timestamp: clock());
          _consecutiveErrors = 0;
          _frames++;
          _publish(frame);
        } catch (e) {
          if (isTransientError?.call(e) ?? false) {
            _lastError = e;
            if (!_running) break;
            _log('取景帧暂不可用（退避 ${transientBackoff.inMilliseconds}ms）：$e');
            await _delay(transientBackoff);
            continue;
          }
          _consecutiveErrors++;
          _lastError = e;
          if (!_running) break;
          _log('取景帧失败（$_consecutiveErrors/$maxConsecutiveErrors）：$e');
          if (_consecutiveErrors >= maxConsecutiveErrors) {
            _running = false;
            _log('取景轮询停止：连续 $maxConsecutiveErrors 次失败');
            onFatal?.call(e);
            break;
          }
        }
        final wait = interval - clock().difference(started);
        if (wait > Duration.zero) {
          await _delay(wait);
        }
      }
    } finally {
      _loopActive = false;
    }
  }

  Future<void> _delay(Duration duration) {
    final completer = Completer<void>();
    _sleepCompleter = completer;
    _delayTimer = Timer(duration, () {
      _delayTimer = null;
      _sleepCompleter = null;
      if (!completer.isCompleted) completer.complete();
    });
    return completer.future;
  }

  void _cancelDelay() {
    _delayTimer?.cancel();
    _delayTimer = null;
    final completer = _sleepCompleter;
    _sleepCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  void _publish(LiveViewFrame frame) {
    _pending = frame;
    _pump();
  }

  /// Coalesces frames produced faster than the listener can consume: at most
  /// one pending frame is kept, and the newest one wins.
  void _pump() {
    if (_pumping || _controller.isClosed) return;
    final frame = _pending;
    if (frame == null) return;
    _pending = null;
    _pumping = true;
    _controller.add(frame);
    _pumping = false;
    if (_pending != null) _pump();
  }

  void _log(String line) {
    final sink = onLog;
    if (sink != null) sink(line);
  }
}
