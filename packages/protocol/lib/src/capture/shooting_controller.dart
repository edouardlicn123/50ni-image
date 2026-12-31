import 'dart:async';

import '../model/device_property_code.dart';
import '../packet/packets.dart';
import '../session/camera_session.dart';
import '../transaction/transaction_engine.dart';
import 'capture_exception.dart';
import 'no_shot_diagnosis.dart';
import 'post_view.dart';
import 'capture_session.dart';

typedef CaptureDelay = Future<void> Function(Duration duration);

/// Result of one still-capture sequence.
class StillCaptureResult {
  const StillCaptureResult({
    this.s2ResponseCode,
    this.postView,
    this.postViewError,
    this.noShot,
    this.shotConfirmed = false,
  });

  /// Response code of the `S2Button` press (`0x2001` on success).
  final int? s2ResponseCode;

  /// Fetched PostView preview when requested and available.
  final PostViewResult? postView;

  /// Error text when the shutter succeeded but the PostView fetch failed.
  final String? postViewError;

  /// Why the camera produced no file, when the camera-side state explains it.
  final NoShotDiagnosis? noShot;

  /// Whether the camera really wrote a file.
  ///
  /// The shutter transactions answer `0x2001` even when the body does not
  /// actuate, so this flag comes from the camera-side counter (`0xD249`
  /// remaining shots) or from a new PostView object — never from the command
  /// response alone.
  final bool shotConfirmed;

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
    this.halfPressHold = const Duration(milliseconds: 900),
    this.s2Hold = const Duration(milliseconds: 80),
    this.s2ReleaseGap = const Duration(milliseconds: 40),
    this.settle = const Duration(milliseconds: 60),
    this.postViewTimeout = const Duration(seconds: 8),
    this.postViewPollInterval = const Duration(milliseconds: 100),
    this.postViewChunkSize = 1024 * 1024,
    this.postViewMaxBytes = 4 * 1024 * 1024,
    this.fallbackRequestOneShooting = true,
    this.focusGate = true,
    this.focusInitialDelay = const Duration(milliseconds: 220),
    this.focusPollInterval = const Duration(milliseconds: 110),
    this.focusMaxWait = const Duration(milliseconds: 600),
    this.focusMaxProbes = 4,
    this.shotConfirmTimeout = const Duration(seconds: 4),
    this.shotPollInterval = const Duration(milliseconds: 120),
    this.autoRepairContentsTransfer = true,
    this.onShutterReleased,
    this.onShotConfirmed,
    this.onLog,
    CaptureDelay? wait,
  }) : wait = wait ?? Future<void>.delayed;

  final CaptureSession session;

  /// How long `S1` is held before `S2` is pressed when the focus gate is
  /// disabled (clamped by callers of the default; kept configurable for
  /// tests).
  final Duration halfPressHold;

  /// Whether the shutter waits for the camera to report a locked focus.
  ///
  /// The camera reports the focus state in `focusIndication (0xD213)`, and
  /// both the official enum and the reference implementation agree that a
  /// fixed half-press delay is the slow way to wait for it: it burns the same
  /// 900 ms whether the lens is already focused or not. The gate never makes
  /// the sequence longer than that blind wait.
  final bool focusGate;

  /// Minimum time between `S1 down` and the first focus check.
  final Duration focusInitialDelay;

  /// Interval between two focus checks.
  final Duration focusPollInterval;

  /// Upper bound for the whole focus gate.
  final Duration focusMaxWait;

  /// Maximum number of property reads the focus gate may spend.
  final int focusMaxProbes;

  /// Called right after the shutter is released, before camera-side shot
  /// confirmation. The UI uses this to show a neutral "shutter sent" state,
  /// never a premature "已拍摄".
  final void Function()? onShutterReleased;

  /// Called once the camera really wrote a file (`0xD249` dropped, `0xD215`
  /// ready bit set, or a new PostView object appeared).
  final void Function()? onShotConfirmed;

  /// `focusIndication (0xD213)` values that mean the lens is focused.
  ///
  /// 2 = `[AF-S]Focussed, AF Locked`, 5 = `[AF-C]Tracking`, 6 =
  /// `[AF-C]Focussed` (official enum; the reference implementation gates on
  /// the same three values).
  static const Set<int> kFocusLockedValues = <int>{2, 5, 6};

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

  /// Upper bound for the camera-side "did the body write a file?" probe.
  final Duration shotConfirmTimeout;

  /// Interval between two remaining-shot counter probes.
  final Duration shotPollInterval;

  /// Whether the app may turn content transfer mode off when the camera
  /// reports it as enabled (`0xD295 = 1`).
  final bool autoRepairContentsTransfer;


  /// When S1/S2 produces no preview, retry once via `RequestOneShooting
  /// (0xD2C7)` Down/Up before reporting failure.
  final bool fallbackRequestOneShooting;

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
  ///
  /// The whole sequence is timed: [onLog] receives one summary line with the
  /// duration of every phase, because "the shot feels slow" is only fixable
  /// once the slow phase is visible.
  Future<StillCaptureResult> captureStill({
    Duration? halfPressHold,
    bool fetchPostView = true,
    Duration? postViewTimeout,
  }) async {
    final total = Stopwatch()..start();
    final phases = <String>[];
    try {
      return await _captureStill(
        halfPressHold: halfPressHold,
        fetchPostView: fetchPostView,
        postViewTimeout: postViewTimeout,
        phases: phases,
      );
    } finally {
      onLog?.call(
        '拍摄时序：合计 ${total.elapsedMilliseconds} ms'
        '（${phases.join('、')}）',
      );
    }
  }

  Future<StillCaptureResult> _captureStill({
    Duration? halfPressHold,
    required bool fetchPostView,
    Duration? postViewTimeout,
    required List<String> phases,
  }) async {
    final phase = Stopwatch()..start();
    void mark(String name) {
      phases.add('$name ${phase.elapsedMilliseconds}ms');
      phase
        ..reset()
        ..start();
    }

    // "Camera accepted the control transaction" is not "camera wrote a file".
    // Only notify the UI after a camera-side signal proves the shot landed.
    var confirmed = false;
    void confirmShot() {
      if (confirmed) return;
      confirmed = true;
      onShotConfirmed?.call();
    }

    // Read the camera-side state before the shutter: it tells us whether the
    // body is even allowed to release the shutter, and it is the only way to
    // tell "the command was accepted" from "the body really shot".
    var before = await _readShootState();
    mark('状态自检');
    onLog?.call('拍摄前状态：${_describeState(before)}');
    if (await _ensureShutterEnabled(before)) {
      before = await _readShootState();
      mark('退出内容传送');
    }

    // A body that is recording does not release the still shutter: the S1/S2
    // transactions are still answered with 0x2001, but no file and no
    // preview appear. Fail fast instead of waiting for a preview that will
    // never come.
    if (before.recording != null && before.recording != 0) {
      final diagnosis = diagnoseNoShot(
        focus: before.focus,
        focusMode: before.focusMode,
        exposureProgram: before.exposureProgram,
        recording: before.recording,
        contentsTransfer: before.contentsTransfer,
        remoteRestriction: before.remoteRestriction,
        disable: before.disable,
        remainingShots: before.remainingShots,
      );
      onLog?.call('相机正在录像，未按下快门：${diagnosis.label}');
      return StillCaptureResult(
        postViewError: '相机正在录像：${diagnosis.label}',
        noShot: diagnosis,
      );
    }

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
    mark('基线快照');

    await _control(
      ControlCode.s1Button,
      ControlValue.buttonDown,
      stage: 'S1 半按',
      context: '快门半按',
    );
    mark('S1按下');

    Object? failure;
    StackTrace? failureStack;
    int? s2Code;
    try {
      await _awaitFocus(halfPressHold);
      mark('合焦门控');
      final s2Down = await _control(
        ControlCode.s2Button,
        ControlValue.buttonDown,
        stage: 'S2 全按',
        context: '快门全按',
      );
      s2Code = s2Down.responseCode;
      mark('S2按下');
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
    mark('快门释放');

    if (failure != null) {
      Error.throwWithStackTrace(failure, failureStack ?? StackTrace.current);
    }

    onLog?.call(
      '快门释放完成（S2 响应 0x${(s2Code ?? 0).toRadixString(16)}）',
    );

    // Two-phase feedback: the shutter is done, the preview is still on its
    // way. The UI reports "已拍摄" now instead of waiting for the download.
    onShutterReleased?.call();

    if (!fetchPostView) {
      await _logShutterState();
      return StillCaptureResult(s2ResponseCode: s2Code);
    }

    // The shutter transactions answer 0x2001 even when the body does not
    // actuate, so "did the camera shoot?" is answered by camera-side state:
    // the `0xD249` remaining-shot counter or the `0xD215` ready bit.
    final confirmation = await _confirmShot(before);
    mark('出片确认');
    if (confirmation.shot) confirmShot();
    final fileReady =
        ShootingFileInfo.fromProperties(session.properties).isReady;
    if (!confirmation.shot &&
        confirmation.counterAvailable &&
        !fileReady &&
        !_hasBlockingState()) {
      // The body wrote no file and reports no shutter-blocking state. Try the
      // alternative trigger once: the official control set has a dedicated
      // single-shot request (`RequestOneShooting 0xD2C7`) besides S1/S2.
      final retried = await _retryOneShooting(s2Code);
      if (retried != null) {
        confirmShot();
        mark('备选触发出片');
        await _logShutterState();
        return retried;
      }
      // One cheap preview probe before declaring the shot lost: a body that
      // exposed the preview without updating the counter still counts.
      final late = await _probePostView(client, baseline);
      if (late == null) {
        await _logShutterState();
        final diagnosis = _diagnose(before, confirmation);
        onLog?.call('未出片：${diagnosis.label}（${diagnosis.details}）');
        return StillCaptureResult(
          s2ResponseCode: s2Code,
          postViewError: '相机未出片：${diagnosis.label}',
          noShot: diagnosis,
        );
      }
      confirmShot();
      mark('PostView获取');
      await _logShutterState();
      return StillCaptureResult(
        s2ResponseCode: s2Code,
        postView: late,
        shotConfirmed: true,
      );
    }

    try {
      final postView = await client!.waitAndFetch(
        after: baseline,
        timeout: postViewTimeout ?? this.postViewTimeout,
        onLog: onLog,
      );
      confirmShot();
      mark('PostView获取');
      await _logShutterState();
      return StillCaptureResult(
        s2ResponseCode: s2Code,
        postView: postView,
        shotConfirmed: true,
      );
    } on CaptureException catch (e) {
      mark('PostView失败');
      if (confirmation.shot) {
        // The camera did write a file (the counter dropped): the preview
        // simply did not arrive. Do not fire the fallback — that would take
        // a second picture.
        await _logShutterState();
        return StillCaptureResult(
          s2ResponseCode: s2Code,
          postViewError: '相机已出片，但未取到预览',
          shotConfirmed: true,
        );
      }
      final readyNow =
          ShootingFileInfo.fromProperties(session.properties).isReady;
      if (!fallbackRequestOneShooting ||
          _hasBlockingState() ||
          readyNow) {
        await _logShutterState();
        final diagnosis = _diagnose(before, confirmation);
        return StillCaptureResult(
          s2ResponseCode: s2Code,
          postViewError: '${e.toString()}；${diagnosis.label}',
          noShot: diagnosis,
        );
      }
      onLog?.call('S1/S2 未检测到出片，尝试 RequestOneShooting(0xD2C7) 备选触发');
      Object? fallbackError;
      try {
        await _control(
          ControlCode.requestOneShooting,
          ControlValue.buttonDown,
          stage: 'RequestOneShooting 按下',
          context: '单张拍摄触发',
          label: 'SDIO_ControlDevice(RequestOneShooting,Down)',
        );
        await wait(const Duration(milliseconds: 40));
        await _control(
          ControlCode.requestOneShooting,
          ControlValue.buttonUp,
          stage: 'RequestOneShooting 释放',
          context: '单张拍摄触发',
          label: 'SDIO_ControlDevice(RequestOneShooting,Up)',
        );
      } catch (error) {
        fallbackError = error;
        onLog?.call('RequestOneShooting 备选触发失败：$error');
      }
      if (fallbackError != null) {
        return StillCaptureResult(
          s2ResponseCode: s2Code,
          postViewError:
              '${e.toString()}；备选 RequestOneShooting 失败：$fallbackError',
        );
      }
      try {
        final postView = await client!.waitAndFetch(
          after: baseline,
          timeout: const Duration(seconds: 6),
          onLog: onLog,
        );
        confirmShot();
        mark('备选预览获取');
        return StillCaptureResult(
          s2ResponseCode: s2Code,
          postView: postView,
          shotConfirmed: true,
        );
      } on CaptureException catch (fallbackProbeError) {
        await _logShutterState();
        final diagnosis = _diagnose(before, confirmation);
        return StillCaptureResult(
          s2ResponseCode: s2Code,
          postViewError: '${e.toString()}；'
              '备选 RequestOneShooting 后仍无预览：${fallbackProbeError.message}；'
              '${diagnosis.label}',
          noShot: diagnosis,
        );
      }
    }
  }

  /// Waits until the camera reports a locked focus, then lets the shutter go.
  ///
  /// Returns the observed `0xD213` value, or `null` when the camera never
  /// reported one. Never throws: a failing probe must not block the shot.
  ///
  /// The fast path uses the cached property value (the live view refreshes
  /// the table every few seconds), so a shot that is already composed costs
  /// nothing. Otherwise the camera is polled like the reference
  /// implementation does: wait, then read `0xD213` every
  /// [focusPollInterval] until it reports a locked focus, bounded by
  /// [focusMaxWait] and [focusMaxProbes].
  Future<int?> _awaitFocus(Duration? halfPressHoldOverride) async {
    if (!focusGate) {
      await wait(halfPressHoldOverride ?? halfPressHold);
      return null;
    }
    int? last = _focusValue();
    if (last != null && kFocusLockedValues.contains(last)) {
      onLog?.call('合焦门控：缓存 0xD213=$last 已合焦，直接按下 S2');
      return last;
    }
    last = await _pollFocus();
    if (last != null && kFocusLockedValues.contains(last)) return last;
    onLog?.call(
      '合焦门控：未等到合焦（最后 0xD213=${last ?? '-'}），继续按下 S2',
    );
    return last;
  }

  /// Polls `0xD213 focusIndication` for a locked focus within [focusMaxWait].
  ///
  /// Returns the last observed value, or `null` when the camera never
  /// reported one. Never throws: a failing probe must not block the shot.
  Future<int?> _pollFocus() async {
    await wait(focusInitialDelay);
    final deadline = DateTime.now().add(focusMaxWait);
    var probes = 0;
    int? last;
    while (probes < focusMaxProbes) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) break;
      probes++;
      try {
        await session.refreshProperties(changesOnly: true);
        last = _focusValue();
      } catch (e) {
        onLog?.call('合焦门控：属性刷新失败（$e），继续按下 S2');
        break;
      }
      if (last != null && kFocusLockedValues.contains(last)) {
        onLog?.call('合焦门控：0xD213=$last 已合焦（第 $probes 次探测）');
        return last;
      }
      final next = deadline.difference(DateTime.now());
      if (next <= Duration.zero) break;
      await wait(next < focusPollInterval ? next : focusPollInterval);
    }
    return last;
  }

  int? _focusValue() =>
      session.properties.intValue(DevicePropCode.focusIndication);

  /// Logs the camera state right after the shutter.
  ///
  /// Runs after the preview fetch so the property refresh does not compete
  /// with the preview download on the shared command channel.
  Future<void> _logShutterState() async {
    if (onLog == null) return;
    try {
      await session.refreshProperties(changesOnly: true);
    } catch (_) {
      // Diagnostics only.
    }
    final props = session.properties;
    String hex(int code) => props.intValue(code)?.toRadixString(16) ?? '-';
    onLog?.call(
      '快门后相机状态：'
      'focusIndication=0x${hex(DevicePropCode.focusIndication)} '
      'shootingFileInfo=0x${hex(DevicePropCode.shootingFileInfo)} '
      'disableIndication=0x${hex(DevicePropCode.disableIndication)} '
      'liveViewStatus=0x${hex(DevicePropCode.liveViewStatus)} '
      'operatingMode=0x${hex(DevicePropCode.operatingMode)} '
      'mediaSlot1Status=0x${hex(DevicePropCode.mediaSlot1Status)} '
      'remoteControlRestriction='
      '0x${hex(DevicePropCode.remoteControlRestrictionStatus)} '
      'contentsTransfer=0x${hex(DevicePropCode.contentsTransferEnableStatus)} '
      'focusMode=0x${hex(DevicePropCode.focusMode)} '
      'exposureProgram=0x${hex(DevicePropCode.exposureProgramMode)} '
      'movieRecordingState=0x${hex(DevicePropCode.movieRecordingState)} '
      'remainingShots='
      '${props.intValue(DevicePropCode.mediaSlot1RemainingNumberShots) ?? '-'}',
    );
  }

  /// Reads the camera-side state that decides whether the body can release
  /// the shutter.
  Future<_ShootState> _readShootState() async {
    // The property table is kept fresh by the event-driven refresh, so the
    // pre-shot state is read from the cache: no extra transaction on the
    // command channel, which matters for the shot latency budget.
    final props = session.properties;
    return _ShootState(
      focus: props.intValue(DevicePropCode.focusIndication),
      focusMode: props.intValue(DevicePropCode.focusMode),
      exposureProgram: props.intValue(DevicePropCode.exposureProgramMode),
      recording: props.intValue(DevicePropCode.movieRecordingState),
      contentsTransfer:
          props.intValue(DevicePropCode.contentsTransferEnableStatus),
      remoteRestriction:
          props.intValue(DevicePropCode.remoteControlRestrictionStatus),
      disable: props.intValue(DevicePropCode.disableIndication),
      remainingShots:
          props.intValue(DevicePropCode.mediaSlot1RemainingNumberShots),
      mediaSlot1Status: props.intValue(DevicePropCode.mediaSlot1Status),
    );
  }

  /// Turns content transfer mode off when the camera is stuck in it.
  ///
  /// Content transfer mode (`0x9212`) puts the body into "importing images
  /// from the connected device" and **disables the shutter release**, which
  /// looks exactly like "the shutter command was accepted but nothing
  /// happened". The repair is guarded: it only runs when the camera reports
  /// `0xD295 = 1`.
  Future<bool> _ensureShutterEnabled(_ShootState state) async {
    if (!autoRepairContentsTransfer) return false;
    if (state.contentsTransfer != 1) return false;
    onLog?.call('相机处于内容传送模式（0xD295=1，机身禁用快门），正在关闭…');
    try {
      final result =
          await session.setContentsTransferMode(mode: 0, selectType: 2);
      if (!result.isOk) {
        onLog?.call('关闭内容传送模式被拒：${result.responseName}');
        return false;
      }
      await wait(const Duration(milliseconds: 600));
      try {
        await session.refreshProperties(changesOnly: true);
      } catch (e) {
        onLog?.call('关闭后属性刷新失败（$e）');
      }
      final after = await _readShootState();
      if (after.contentsTransfer == 1) {
        onLog?.call('已发关闭指令，但 0xD295 仍为 1（机身可能仍显示「导入影像」）');
        return false;
      }
      onLog?.call('已关闭内容传送模式（0xD295=${after.contentsTransfer ?? '-'}）');
      return true;
    } catch (e) {
      onLog?.call('关闭内容传送模式异常：$e');
      return false;
    }
  }

  /// Waits for a camera-side signal that a file was written.
  ///
  /// Two independent signals are accepted: `0xD249 mediaSlot1RemainingNumberShots`
  /// drops, or `0xD215 shootingFileInfo` sets bit15 (the official app's signal).
  /// The first probe reads the full property table (`changesOnly: false`) so a
  /// camera that only reports changed properties on a full dump is not missed;
  /// `counterAvailable` is false when the camera reports no usable baseline,
  /// in which case the caller falls back to the PostView probe.
  Future<_ShotConfirmation> _confirmShot(_ShootState before) async {
    final baseline = before.remainingShots;
    // A counter of zero is not a usable baseline: the body reports zero
    // while it is recording and for a while afterwards, so "the counter
    // did not change" would say nothing. Still check `0xD215` once in case
    // the body finished writing a file without restoring the counter.
    if (baseline == null || baseline <= 0) {
      try {
        await session.refreshProperties(changesOnly: false);
      } catch (e) {
        onLog?.call('出片确认：属性刷新失败（$e）');
      }
      final ready =
          ShootingFileInfo.fromProperties(session.properties).isReady;
      if (ready) {
        onLog?.call('出片确认：可拍张数基线不可用，但 0xD215 bit15 已置位');
        return const _ShotConfirmation(
          shot: true,
          counterAvailable: false,
          fileReady: true,
        );
      }
      onLog?.call('出片确认：可拍张数基线不可用（${baseline ?? '-'}），改用预览探测');
      return const _ShotConfirmation(shot: false, counterAvailable: false);
    }
    final deadline = DateTime.now().add(shotConfirmTimeout);
    var probes = 0;
    int? remaining = baseline;
    while (true) {
      probes++;
      try {
        await session.refreshProperties(changesOnly: probes > 1);
        remaining = session.properties
            .intValue(DevicePropCode.mediaSlot1RemainingNumberShots);
      } catch (e) {
        onLog?.call('出片确认：属性刷新失败（$e）');
      }
      final ready =
          ShootingFileInfo.fromProperties(session.properties).isReady;
      final dropped = remaining != null && remaining < baseline;
      if (ready || dropped) {
        onLog?.call(
          '出片确认：${ready ? '0xD215 bit15 就绪' : '剩余张数 $baseline → $remaining'}'
          '（第 $probes 次探测）',
        );
        return _ShotConfirmation(
          shot: true,
          counterAvailable: true,
          remaining: remaining,
          fileReady: ready,
        );
      }
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) break;
      await wait(left < shotPollInterval ? left : shotPollInterval);
    }
    onLog?.call('出片确认：剩余张数未变（$baseline，探测 $probes 次）');
    return _ShotConfirmation(
      shot: false,
      counterAvailable: true,
      remaining: remaining,
    );
  }

  /// Whether the camera reports a state that blocks still shutter release.
  ///
  /// Used to avoid firing the `RequestOneShooting (0xD2C7)` fallback when the
  /// body itself refuses to shoot (content transfer / recording / menu /
  /// remote restriction / zero remaining shots) — that would only produce
  /// confusing double triggers and misleading errors.
  bool _hasBlockingState() {
    final props = session.properties;
    return props.intValue(DevicePropCode.contentsTransferEnableStatus) == 1 ||
        (props.intValue(DevicePropCode.movieRecordingState) ?? 0) != 0 ||
        (props.intValue(DevicePropCode.remoteControlRestrictionStatus) ?? 0) !=
            0 ||
        (props.intValue(DevicePropCode.disableIndication) ?? 0) != 0 ||
        props.intValue(DevicePropCode.mediaSlot1RemainingNumberShots) == 0;
  }

  /// Fires `RequestOneShooting (0xD2C7)` once and checks whether the body
  /// wrote a file.
  ///
  /// Returns the capture result when the camera produced a preview, or
  /// `null` when the trigger did not help.
  Future<StillCaptureResult?> _retryOneShooting(int? s2Code) async {
    if (!fallbackRequestOneShooting) return null;
    onLog?.call('S1/S2 未出片，尝试 RequestOneShooting(0xD2C7) 备选触发');
    try {
      await _control(
        ControlCode.requestOneShooting,
        ControlValue.buttonDown,
        stage: 'RequestOneShooting 按下',
        context: '单张拍摄触发',
        label: 'SDIO_ControlDevice(RequestOneShooting,Down)',
      );
      await wait(const Duration(milliseconds: 40));
      await _control(
        ControlCode.requestOneShooting,
        ControlValue.buttonUp,
        stage: 'RequestOneShooting 释放',
        context: '单张拍摄触发',
        label: 'SDIO_ControlDevice(RequestOneShooting,Up)',
      );
    } catch (error) {
      onLog?.call('RequestOneShooting 备选触发失败：$error');
      return null;
    }
    await wait(const Duration(milliseconds: 600));
    final after = await _confirmShot(_readShootStateSync());
    if (!after.shot) {
      onLog?.call('RequestOneShooting 之后仍未出片');
      return null;
    }
    onLog?.call('RequestOneShooting 触发成功（剩余张数 ${after.remaining}）');
    return StillCaptureResult(
      s2ResponseCode: s2Code,
      shotConfirmed: true,
      postViewError: '相机已出片（由 RequestOneShooting 触发），但未取到预览',
    );
  }

  /// The camera-side state without touching the command channel.
  _ShootState _readShootStateSync() {
    final props = session.properties;
    return _ShootState(
      focus: props.intValue(DevicePropCode.focusIndication),
      focusMode: props.intValue(DevicePropCode.focusMode),
      exposureProgram: props.intValue(DevicePropCode.exposureProgramMode),
      recording: props.intValue(DevicePropCode.movieRecordingState),
      contentsTransfer:
          props.intValue(DevicePropCode.contentsTransferEnableStatus),
      remoteRestriction:
          props.intValue(DevicePropCode.remoteControlRestrictionStatus),
      disable: props.intValue(DevicePropCode.disableIndication),
      remainingShots:
          props.intValue(DevicePropCode.mediaSlot1RemainingNumberShots),
      mediaSlot1Status: props.intValue(DevicePropCode.mediaSlot1Status),
    );
  }

  /// Probes the PostView handle once and downloads the preview when it is
  /// new. Returns `null` when there is no new preview yet.
  Future<PostViewResult?> _probePostView(
    PostViewClient? client,
    PostViewIdentity? baseline,
  ) async {
    if (client == null) return null;
    return client.probeOnce(after: baseline, onLog: onLog);
  }

  /// Builds the camera-side explanation for a shot that never landed.
  NoShotDiagnosis _diagnose(
    _ShootState before,
    _ShotConfirmation confirmation,
  ) {
    final props = session.properties;
    return diagnoseNoShot(
      focus: props.intValue(DevicePropCode.focusIndication),
      focusMode: props.intValue(DevicePropCode.focusMode),
      exposureProgram: props.intValue(DevicePropCode.exposureProgramMode),
      recording: props.intValue(DevicePropCode.movieRecordingState),
      contentsTransfer:
          props.intValue(DevicePropCode.contentsTransferEnableStatus),
      remoteRestriction:
          props.intValue(DevicePropCode.remoteControlRestrictionStatus),
      disable: props.intValue(DevicePropCode.disableIndication),
      remainingShots:
          props.intValue(DevicePropCode.mediaSlot1RemainingNumberShots),
      extra: confirmation.counterAvailable ? '剩余张数未变' : '',
    );
  }

  /// One-line summary of the camera-side state, for the log.
  String _describeState(_ShootState state) {
    String hex(int? value) =>
        value == null ? '-' : '0x${value.toRadixString(16)}';
    return '合焦=${hex(state.focus)} 对焦模式=${hex(state.focusMode)} '
        '拍摄模式=${hex(state.exposureProgram)} '
        '录像状态=${hex(state.recording)} '
        '内容传送=${hex(state.contentsTransfer)} '
        '遥控限制=${hex(state.remoteRestriction)} '
        '机身禁用=${hex(state.disable)} '
        '可拍张数=${state.remainingShots ?? '-'} '
        '卡槽=${hex(state.mediaSlot1Status)}';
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
    onLog?.call(
      '控制 0x${controlCode.toRadixString(16)} value=$value → '
      '0x${result.responseCode.toRadixString(16)}',
    );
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

/// Camera-side state sampled before and after the shutter sequence.
class _ShootState {
  const _ShootState({
    this.focus,
    this.focusMode,
    this.contentsTransfer,
    this.remoteRestriction,
    this.disable,
    this.remainingShots,
    this.mediaSlot1Status,
    this.recording,
    this.exposureProgram,
  });

  /// `0xD213 focusIndication`.
  final int? focus;

  /// `0x500A focusMode`.
  final int? focusMode;

  /// `0xD21D movieRecordingState`.
  final int? recording;

  /// `0x500E exposureProgramMode`.
  final int? exposureProgram;

  /// `0xD295 contentsTransferEnableStatus`.
  final int? contentsTransfer;

  /// `0xD264 remoteControlRestrictionStatus`.
  final int? remoteRestriction;

  /// `0xD21A disableIndication`.
  final int? disable;

  /// `0xD249 mediaSlot1RemainingNumberShots`.
  final int? remainingShots;

  /// `0xD248 mediaSlot1Status`.
  final int? mediaSlot1Status;
}

/// Outcome of the "did the camera write a file?" probe.
class _ShotConfirmation {
  const _ShotConfirmation({
    required this.shot,
    required this.counterAvailable,
    this.remaining,
    this.fileReady = false,
  });

  /// The camera wrote a file (`0xD249` dropped or `0xD215` bit15 set).
  final bool shot;

  /// Whether the camera reports a usable `0xD249` baseline.
  final bool counterAvailable;

  /// Last observed remaining-shot count.
  final int? remaining;

  /// Whether `0xD215 shootingFileInfo` reported a ready shot.
  final bool fileReady;
}
