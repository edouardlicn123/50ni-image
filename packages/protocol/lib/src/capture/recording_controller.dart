import 'dart:async';

import '../model/device_property_code.dart';
import '../packet/packets.dart';
import '../sdio/property_codec.dart';
import '../session/camera_session.dart';
import '../transaction/transaction_engine.dart';
import 'capture_exception.dart';
import 'property_watcher.dart';
import 'shooting_controller.dart' show CaptureDelay;
import 'capture_session.dart';

/// Snapshot of the A7C movie-recording related properties.
///
/// `0xD21D Movie Recording State` is `Range 0..2` on ILCE-7C 2.03:
/// `0` = not recording (confirmed idle in the golden dump); non-zero is
/// treated as recording/active until the exact 1/2 meanings are verified on
/// hardware. `0xD261 Recording Time` (seconds) is read when the camera
/// exposes/enables it.
class MovieRecordingStatus {
  const MovieRecordingStatus({
    this.stateRaw,
    this.recordingSeconds,
    this.hasStateProperty = false,
    this.hasTimeProperty = false,
  });

  final int? stateRaw;
  final int? recordingSeconds;
  final bool hasStateProperty;
  final bool hasTimeProperty;

  bool get isRecording => (stateRaw ?? 0) != 0;

  factory MovieRecordingStatus.fromProperties(DevicePropertySet properties) {
    final state = properties[DevicePropCode.movieRecordingState];
    final time = properties[DevicePropCode.recordingTime];
    return MovieRecordingStatus(
      stateRaw: state?.currentInt,
      recordingSeconds: time?.currentInt,
      hasStateProperty: state != null,
      hasTimeProperty: time != null,
    );
  }
}

/// Outcome of a start/stop request.
class MovieRecordingChange {
  const MovieRecordingChange({
    required this.changed,
    required this.nowRecording,
    required this.confirmedByEvent,
    required this.status,
  });

  /// False when the camera was already in the requested state (no tap sent).
  final bool changed;

  /// State observed after the request.
  final bool nowRecording;

  /// True when a property/capture event was observed while confirming.
  final bool confirmedByEvent;

  final MovieRecordingStatus status;
}

/// M4-2 movie recording start/stop via `MovieRecButton (0xD2C8)`.
///
/// A tap is `Down (2) → hold 80 ms → Up (1)`, then the controller watches
/// `0xD21D` through property-change events + `0x9209 [1]` until the requested
/// state is confirmed or [confirmTimeout] elapses.
class RecordingController {
  RecordingController(
    this.session, {
    this.buttonHold = const Duration(milliseconds: 80),
    this.buttonSettle = const Duration(milliseconds: 80),
    this.confirmTimeout = const Duration(seconds: 5),
    this.pollInterval = const Duration(milliseconds: 200),
    CaptureDelay? wait,
  }) : wait = wait ?? Future<void>.delayed;

  final CaptureSession session;
  final Duration buttonHold;
  final Duration buttonSettle;
  final Duration confirmTimeout;
  final Duration pollInterval;
  final CaptureDelay wait;

  /// Refreshes `0x9209 [1]` and returns the current recording state.
  Future<MovieRecordingStatus> readStatus() async {
    try {
      await session.refreshProperties(changesOnly: true);
    } on SessionException catch (e) {
      throw CaptureException(
        '读取录像状态',
        e.message,
        code: e.code,
        hint: captureFailureHint(e.code, context: '读取录像状态'),
      );
    }
    return MovieRecordingStatus.fromProperties(session.properties);
  }

  /// Starts recording; returns immediately if already recording.
  Future<MovieRecordingChange> start() => setRecording(true);

  /// Stops recording; returns immediately if already idle.
  Future<MovieRecordingChange> stop() => setRecording(false);

  /// Toggles recording based on the current `0xD21D` state.
  Future<MovieRecordingChange> toggle() async {
    final status = await readStatus();
    return setRecording(!status.isRecording);
  }

  /// Taps `MovieRecButton` and confirms the requested [recording] state.
  Future<MovieRecordingChange> setRecording(bool recording) async {
    final before = await readStatus();
    if (before.isRecording == recording) {
      return MovieRecordingChange(
        changed: false,
        nowRecording: before.isRecording,
        confirmedByEvent: false,
        status: before,
      );
    }

    var eventObserved = false;
    final sub = session.events.listen((event) {
      if (PropertyWatcher.isPropertyEvent(event)) eventObserved = true;
    });
    try {
      await _tapMovieRecButton();
      final DevicePropertySet properties;
      try {
        properties =
            await PropertyWatcher(session, pollInterval: pollInterval).waitFor(
          predicate: (props) =>
              MovieRecordingStatus.fromProperties(props).isRecording ==
              recording,
          timeout: confirmTimeout,
          stage: '录像状态确认(0xD21D)',
          timeoutHint: recording
              ? '已按录像键但相机未进入录制：确认相机在视频拍摄模式、存储卡可用；'
                  '若 0xD21D 一直为 0，请在真机记录该现象。'
              : '已按录像键但相机仍在录制：等待相机写入完成后再试。',
        );
      } on CaptureException {
        rethrow;
      } on SessionException catch (e) {
        throw CaptureException(
          '录像状态确认(0xD21D)',
          e.message,
          code: e.code,
          hint: captureFailureHint(e.code, context: '确认录像状态'),
        );
      }
      final status = MovieRecordingStatus.fromProperties(properties);
      return MovieRecordingChange(
        changed: true,
        nowRecording: status.isRecording,
        confirmedByEvent: eventObserved,
        status: status,
      );
    } finally {
      // Cancellation takes effect synchronously (see PropertyWatcher).
      unawaited(sub.cancel());
    }
  }

  Future<void> _tapMovieRecButton() async {
    await _control(
      ControlCode.movieRecButton,
      ControlValue.buttonDown,
      stage: 'MovieRecButton 按下',
    );
    await wait(buttonHold);
    await _control(
      ControlCode.movieRecButton,
      ControlValue.buttonUp,
      stage: 'MovieRecButton 抬起',
    );
    await wait(buttonSettle);
  }

  Future<TransactionResult> _control(
    int controlCode,
    int value, {
    required String stage,
  }) async {
    TransactionResult result;
    try {
      result = await session.controlDevice(
        controlCode,
        value,
        label: 'SDIO_ControlDevice(0x${controlCode.toRadixString(16)},$value)',
      );
    } on SessionException catch (e) {
      throw CaptureException(
        stage,
        e.message,
        code: e.code,
        hint: captureFailureHint(e.code, context: '录像按键'),
      );
    } on TransactionException catch (e) {
      throw CaptureException(
        stage,
        e.message,
        code: e.code,
        hint: captureFailureHint(e.code, context: '录像按键'),
      );
    } catch (e) {
      throw CaptureException(
        stage,
        '$e',
        hint: captureFailureHint(null, context: '录像按键'),
      );
    }
    if (!result.isOk) {
      throw CaptureException(
        stage,
        '${result.responseName}（0x${result.responseCode.toRadixString(16)}）',
        code: result.responseCode,
        hint: captureFailureHint(result.responseCode, context: '录像按键'),
      );
    }
    return result;
  }
}
