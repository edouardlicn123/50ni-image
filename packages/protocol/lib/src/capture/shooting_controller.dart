import '../packet/packets.dart';
import '../session/camera_session.dart';
import '../transaction/transaction_engine.dart';
import 'capture_exception.dart';
import 'post_view.dart';
import 'capture_session.dart';

typedef CaptureDelay = Future<void> Function(Duration duration);

/// Result of one still-capture sequence.
class StillCaptureResult {
  const StillCaptureResult({
    this.s2ResponseCode,
    this.postView,
    this.postViewError,
  });

  /// Response code of the `S2Button` press (`0x2001` on success).
  final int? s2ResponseCode;

  /// Fetched PostView preview when requested and available.
  final PostViewResult? postView;

  /// Error text when the shutter succeeded but the PostView fetch failed.
  final String? postViewError;

  bool get hasPostView => postView != null;
}

/// M4-1 still capture + shutter timing.
///
/// Sequence (matches the reference implementation's A7-class timing, see
/// `docs/spec/06-events-and-controls.md` §2.2):
/// `S1 down → hold → S2 down → S2 up → S1 up` with all releases attempted
/// even when a step fails, so the camera never leaves a button pressed.
///
/// Control transactions are never retried.
class ShootingController {
  ShootingController(
    this.session, {
    this.halfPressHold = const Duration(milliseconds: 160),
    this.s2Hold = const Duration(milliseconds: 80),
    this.s2ReleaseGap = const Duration(milliseconds: 40),
    this.settle = const Duration(milliseconds: 60),
    this.postViewTimeout = const Duration(seconds: 8),
    this.postViewPollInterval = const Duration(milliseconds: 200),
    this.postViewChunkSize = 512 * 1024,
    this.postViewMaxBytes = 4 * 1024 * 1024,
    this.onLog,
    CaptureDelay? wait,
  }) : wait = wait ?? Future<void>.delayed;

  final CaptureSession session;

  /// How long `S1` is held before `S2` is pressed (clamped by callers of the
  /// default; kept configurable for tests).
  final Duration halfPressHold;

  /// Gap between `S2 down` and `S2 up`.
  final Duration s2Hold;

  /// Gap between `S2 up` and `S1 up`.
  final Duration s2ReleaseGap;

  /// Post-release settle delay before reporting success.
  final Duration settle;

  final Duration postViewTimeout;
  final Duration postViewPollInterval;
  final int postViewChunkSize;
  final int postViewMaxBytes;

  /// Optional diagnostic log sink (PostView probes, chunk warnings).
  final void Function(String line)? onLog;
  final CaptureDelay wait;

  /// Presses the shutter half-way (`S1Button` Down).
  Future<void> halfPress() async {
    await _control(
      ControlCode.s1Button,
      ControlValue.buttonDown,
      stage: 'S1 半按',
      context: '快门半按',
    );
  }

  /// Releases the shutter (`S1Button` Up).
  Future<void> releaseHalfPress() async {
    await _control(
      ControlCode.s1Button,
      ControlValue.buttonUp,
      stage: 'S1 释放',
      context: '快门半按',
    );
  }

  /// Fires the single-shot trigger `RequestOneShooting (0xD2C7)`.
  ///
  /// The control value is sent as `Down (2)` (u16 LE), matching the other
  /// button codes; the exact trigger semantics still need M4 hardware
  /// confirmation on the A7C.
  Future<TransactionResult> requestOneShooting() {
    return _control(
      ControlCode.requestOneShooting,
      ControlValue.buttonDown,
      stage: 'RequestOneShooting',
      context: '单张拍摄触发',
      label: 'SDIO_ControlDevice(RequestOneShooting,Down)',
    );
  }

  /// Runs the full still-capture sequence and optionally downloads the
  /// PostView preview (M4-4).
  ///
  /// When [fetchPostView] is true, a preview failure does not invalidate the
  /// shutter release: [StillCaptureResult.postViewError] carries the reason.
  Future<StillCaptureResult> captureStill({
    Duration? halfPressHold,
    bool fetchPostView = true,
    Duration? postViewTimeout,
  }) async {
    final PostViewClient? client = fetchPostView
        ? PostViewClient(
            session,
            pollInterval: postViewPollInterval,
            chunkSize: postViewChunkSize,
            maxBytes: postViewMaxBytes,
          )
        : null;
    // Remember which preview (if any) is already exposed at 0xFFFFC001 so the
    // same old object is not mistaken for the new shot afterwards.
    final baseline =
        client == null ? null : await client.snapshot(onLog: onLog);

    await _control(
      ControlCode.s1Button,
      ControlValue.buttonDown,
      stage: 'S1 半按',
      context: '快门半按',
    );

    Object? failure;
    StackTrace? failureStack;
    int? s2Code;
    try {
      await wait(halfPressHold ?? this.halfPressHold);
      final s2Down = await _control(
        ControlCode.s2Button,
        ControlValue.buttonDown,
        stage: 'S2 全按',
        context: '快门全按',
      );
      s2Code = s2Down.responseCode;
      await wait(s2Hold);
    } catch (e, st) {
      failure = e;
      failureStack = st;
    } finally {
      // Always attempt to release S2 and S1 (best effort) while preserving
      // the first failure.
      try {
        await _control(
          ControlCode.s2Button,
          ControlValue.buttonUp,
          stage: 'S2 释放',
          context: '快门全按',
        );
      } catch (e, st) {
        if (failure == null) {
          failure = e;
          failureStack = st;
        }
      }
      try {
        await wait(s2ReleaseGap);
      } catch (_) {
        // Ignore delay failures in cleanup.
      }
      try {
        await _control(
          ControlCode.s1Button,
          ControlValue.buttonUp,
          stage: 'S1 释放',
          context: '快门半按',
        );
      } catch (e, st) {
        if (failure == null) {
          failure = e;
          failureStack = st;
        }
      }
      try {
        await wait(settle);
      } catch (_) {
        // Ignore delay failures in cleanup.
      }
    }

    if (failure != null) {
      Error.throwWithStackTrace(failure, failureStack ?? StackTrace.current);
    }

    onLog?.call(
      '快门释放完成（S2 响应 0x${(s2Code ?? 0).toRadixString(16)}）',
    );

    if (!fetchPostView) {
      return StillCaptureResult(s2ResponseCode: s2Code);
    }

    try {
      final postView = await client!.waitAndFetch(
        after: baseline,
        timeout: postViewTimeout ?? this.postViewTimeout,
        onLog: onLog,
      );
      return StillCaptureResult(
        s2ResponseCode: s2Code,
        postView: postView,
      );
    } on CaptureException catch (e) {
      return StillCaptureResult(
        s2ResponseCode: s2Code,
        postViewError: e.toString(),
      );
    }
  }

  Future<TransactionResult> _control(
    int controlCode,
    int value, {
    required String stage,
    required String context,
    String? label,
  }) async {
    TransactionResult result;
    try {
      result = await session.controlDevice(
        controlCode,
        value,
        label: label ??
            'SDIO_ControlDevice(0x${controlCode.toRadixString(16)},$value)',
      );
    } on SessionException catch (e) {
      throw CaptureException(
        stage,
        e.message,
        code: e.code,
        hint: captureFailureHint(e.code, context: context),
      );
    } on TransactionException catch (e) {
      throw CaptureException(
        stage,
        e.message,
        code: e.code,
        hint: captureFailureHint(e.code, context: context),
      );
    } catch (e) {
      throw CaptureException(
        stage,
        '$e',
        hint: captureFailureHint(null, context: context),
      );
    }
    if (!result.isOk) {
      throw CaptureException(
        stage,
        '${result.responseName}（0x${result.responseCode.toRadixString(16)}）',
        code: result.responseCode,
        hint: captureFailureHint(result.responseCode, context: context),
      );
    }
    return result;
  }
}
