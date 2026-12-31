import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:protocol/protocol.dart';

/// Property codes exposed in the M4 parameter panel, in display order.
const List<int> kParameterPanelCodes = <int>[
  DevicePropCode.exposureProgramMode,
  DevicePropCode.isoSensitivity,
  DevicePropCode.fNumber,
  DevicePropCode.shutterSpeed,
  DevicePropCode.exposureBiasCompensation,
  DevicePropCode.whiteBalance,
  DevicePropCode.focusMode,
  DevicePropCode.focusArea,
];

/// Short Chinese titles for the parameter panel.
const Map<int, String> kParameterTitles = <int, String>{
  DevicePropCode.exposureProgramMode: '拍摄模式',
  DevicePropCode.isoSensitivity: 'ISO',
  DevicePropCode.fNumber: '光圈',
  DevicePropCode.shutterSpeed: '快门',
  DevicePropCode.exposureBiasCompensation: '曝光补偿',
  DevicePropCode.whiteBalance: '白平衡',
  DevicePropCode.focusMode: '对焦模式',
  DevicePropCode.focusArea: '对焦区域',
};

/// Title for [code], falling back to its hex code.
String parameterTitle(int code) =>
    kParameterTitles[code] ?? '0x${code.toRadixString(16).padLeft(4, '0')}';

/// Runs an action without concurrent LiveView polling on the command channel.
typedef ExclusiveRunner = Future<T> Function<T>(Future<T> Function() action);

/// App-layer M4 controller: wraps the protocol capture controllers on top of
/// the LiveView session and exposes UI-ready state.
///
/// One instance is bound to one [session]; the page recreates it after a
/// reconnect.
class CaptureController extends ChangeNotifier {
  CaptureController(
    this.session, {
    ShootingController? shooting,
    RecordingController? recording,
    PropertyEditor? editor,
    this.runExclusive,
    this.captureTimeout = const Duration(seconds: 30),
    this.stillReadyTimeout = const Duration(seconds: 8),
    this.onCaptureLog,
  })  : recording = recording ?? RecordingController(session),
        editor = editor ?? PropertyEditor(session) {
    // Built in the constructor body so the shutter / confirmation callbacks
    // can reach this controller: "shutter sent" is neutral, and "已拍摄" is
    // only shown after camera-side evidence proves a file was written.
    this.shooting = shooting ??
        ShootingController(
          session,
          onLog: _onCaptureLog,
          onShutterReleased: _onShutterReleased,
          onShotConfirmed: _onShotConfirmed,
        );
  }

  final CaptureSession session;
  late final ShootingController shooting;
  final RecordingController recording;
  final PropertyEditor editor;

  /// Optional hook to pause LiveView polling while control commands are sent.
  final ExclusiveRunner? runExclusive;

  /// Upper bound for one [captureStill] sequence; keeps the shutter button
  /// from spinning forever when the camera link drops mid-shot.
  final Duration captureTimeout;

  /// How long to wait for the camera to become still-capable again after a
  /// movie recording was stopped.
  final Duration stillReadyTimeout;

  /// Optional sink for capture diagnostics (used by LiveViewController so
  /// `[cap]` lines stay inspectable in-app even when the ROM hides `I/flutter`).
  final void Function(String line)? onCaptureLog;

  Future<T> _exclusive<T>(Future<T> Function() action) =>
      runExclusive == null ? action() : runExclusive!(action);

  bool _capturing = false;
  bool _recordingBusy = false;
  bool _captureFailed = false;
  bool _recordingFailed = false;
  bool _disposed = false;
  PostViewResult? _postView;
  String? _captureMessage;
  String? _recordingMessage;
  final List<String> _captureLogs = <String>[];
  final Set<int> _writing = <int>{};
  final Map<int, PropertyWriteResult> _writeResults =
      <int, PropertyWriteResult>{};

  bool get isCapturing => _capturing;
  bool get isRecordingBusy => _recordingBusy;
  bool get isBusy => _capturing || _recordingBusy;

  PostViewResult? get postView => _postView;
  String? get captureMessage => _captureMessage;
  bool get captureFailed => _captureFailed;
  String? get recordingMessage => _recordingMessage;
  bool get recordingFailed => _recordingFailed;

  /// Recent capture-phase diagnostics (newest last, bounded ring buffer).
  List<String> get captureLogs => List<String>.unmodifiable(_captureLogs);

  /// Current recording state from the shared property table (`0xD21D`).
  bool get isRecording =>
      MovieRecordingStatus.fromProperties(session.properties).isRecording;

  /// `0xD261 Recording Time` in seconds when the camera reports it.
  int? get recordingSeconds =>
      session.properties[DevicePropCode.recordingTime]?.currentInt;

  bool isWriting(int code) => _writing.contains(code);
  PropertyWriteResult? writeResult(int code) => _writeResults[code];

  /// Current capability-driven description of [code], or `null` if absent.
  PropertyControl? describe(int code) => editor.describe(code);

  /// Validation reason for writing [value] to [code], or `null` when valid.
  String? validate(int code, Object value) => editor.validate(code, value);

  /// Called by the shooting controller as soon as the shutter is released.
  ///
  /// `0x2001 OK` alone does not prove the body took a photo, so the UI uses a
  /// neutral intermediate message until [onShotConfirmed] fires.
  void _onShutterReleased() {
    if (_disposed) return;
    _captureMessage = '快门已发出 · 正在确认出片…';
    _notify();
  }

  /// Called once the camera reports a file (counter drop / `0xD215` / PostView).
  void _onShotConfirmed() {
    if (_disposed) return;
    _captureMessage = '已拍摄 · 正在取预览…';
    _notify();
  }

  void _onCaptureLog(String line) {
    _captureLogs.add('[cap] $line');
    if (_captureLogs.length > 40) {
      _captureLogs.removeRange(0, _captureLogs.length - 40);
    }
    debugPrint('[cap] $line');
    onCaptureLog?.call('[cap] $line');
  }

  /// Runs the full still-capture sequence and keeps the PostView preview (or
  /// the failure text) for the UI.
  Future<void> captureStill() async {
    if (_capturing || _recordingBusy) return;
    _capturing = true;
    _captureFailed = false;
    _captureMessage = null;
    _recordingMessage = null;
    _postView = null;
    _notify();
    try {
      // A recording body does not release the still shutter: the S1/S2
      // transactions are still answered with 0x2001, but no file and no
      // preview appear. Stop the recording first so that the shutter
      // button always means "take a photo".
      if (isRecording) {
        debugPrint('[cap] 相机正在录像，先停止录像再拍照');
        final change = await _exclusive(() => recording.setRecording(false));
        if (change.nowRecording) {
          _captureFailed = true;
          _captureMessage = '相机仍在录像，无法拍照：请先停止录像再拍照片。';
          return;
        }
        await _exclusive(
          () => _waitUntilStillReady(stillReadyTimeout),
        );
      }

      // A dropped camera Wi-Fi leaves each PTP transaction waiting its own
      // 5s timeout (S1/S2/release/PostView/...), which can add up to a minute
      // of a spinning shutter button. Bound the whole sequence so the UI
      // always settles with an actionable message.
      final result = await _exclusive(() => shooting.captureStill())
          .timeout(captureTimeout);
      _postView = result.postView;
      if (result.postViewError != null) {
        // Control responses alone do not prove the camera took a photo:
        // keep the wording honest until a new PostView object is observed.
        final diagnosis = result.noShot;
        if (diagnosis != null) {
          _captureFailed = true;
          _captureMessage =
              '拍照失败：${diagnosis.label}（${diagnosis.details}）'
              '。${_noShotAdvice(diagnosis)}';
        } else if (result.shotConfirmed) {
          _captureFailed = false;
          _captureMessage = '已拍摄 · 预览未取到';
        } else {
          _captureFailed = true;
          _captureMessage =
              '快门指令已发出，但未确认相机出片：${result.postViewError}';
        }
      } else if (result.postView != null) {
        _captureFailed = false;
        _captureMessage = '已拍摄 · 预览 ${_kb(result.postView!.jpeg.length)}';
      } else {
        _captureFailed = false;
        _captureMessage = '已拍摄';
      }
    } on TimeoutException {
      _captureFailed = true;
      _captureMessage = '拍摄超时：相机网络可能已断开，请重新连接相机 Wi-Fi 后重试';
    } on CaptureException catch (e) {
      _captureFailed = true;
      _captureMessage = e.toString();
    } catch (e) {
      _captureFailed = true;
      _captureMessage = '拍摄失败：$e';
    } finally {
      _capturing = false;
      _notify();
    }
  }

  /// Toggles movie recording based on `0xD21D`.
  Future<void> toggleRecording() async {
    if (_recordingBusy || _capturing) return;
    _recordingBusy = true;
    _recordingFailed = false;
    _recordingMessage = null;
    _captureMessage = null;
    _notify();
    try {
      final change = await _exclusive(() => recording.toggle());
      if (!change.changed) {
        _recordingFailed = false;
        _recordingMessage = change.nowRecording ? '相机已在录像中' : '相机未在录像';
      } else if (change.nowRecording) {
        _recordingFailed = false;
        _recordingMessage = change.confirmedByEvent ? '开始录像（事件确认）' : '开始录像';
      } else {
        _recordingFailed = false;
        _recordingMessage = '已停止录像';
      }
    } on CaptureException catch (e) {
      _recordingFailed = true;
      _recordingMessage = e.toString();
    } catch (e) {
      _recordingFailed = true;
      _recordingMessage = '录像操作失败：$e';
    } finally {
      _recordingBusy = false;
      _notify();
    }
  }

  /// Validated `0x9205` write with confirmation; keeps the result per code.
  Future<PropertyWriteResult?> writeProperty(int code, Object value) async {
    if (_writing.contains(code)) return null;
    _writing.add(code);
    _notify();
    try {
      final result = await editor.write(code, value);
      _writeResults[code] = result;
      return result;
    } on CaptureException catch (e) {
      final result = PropertyWriteResult(
        ok: false,
        confirmed: false,
        message: e.message,
        hint: e.hint,
      );
      _writeResults[code] = result;
      return result;
    } catch (e) {
      final result = PropertyWriteResult(
        ok: false,
        confirmed: false,
        message: '$e',
      );
      _writeResults[code] = result;
      return result;
    } finally {
      _writing.remove(code);
      _notify();
    }
  }

  /// Clears the held PostView preview (after the preview sheet is dismissed).
  void dismissPostView() {
    if (_postView == null) return;
    _postView = null;
    _notify();
  }

  /// Waits until the camera reports that it can take a still again.
  ///
  /// After a movie recording the body finalises the file asynchronously:
  /// the remaining-shot counter stays at `0` for a while and the still
  /// shutter is refused until the camera is back in a still mode.
  Future<void> _waitUntilStillReady(Duration timeout) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      try {
        await session.refreshProperties(changesOnly: true);
      } catch (_) {
        // Diagnostics only; the timeout below is the real result.
      }
      final shots = session.properties.intValue(
        DevicePropCode.mediaSlot1RemainingNumberShots,
      );
      if (shots == null) {
        // The camera does not report the counter: there is nothing to
        // wait for.
        return;
      }
      if (shots > 0) {
        debugPrint('[cap] 相机已可拍静态照片（可拍张数=$shots）');
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    debugPrint('[cap] 等待相机回到静态拍摄模式超时');
  }

  /// Actionable advice for a shot the camera did not take.
  String _noShotAdvice(NoShotDiagnosis diagnosis) =>
      switch (diagnosis.reason) {
        NoShotReason.notFocused =>
          '请在相机上先完成对焦（半按快门或切到手动对焦），或让画面亮一些再试。',
        NoShotReason.contentsTransferMode =>
          '请在相机屏幕上退出「正在从连接的设备导入影像」状态后重试。',
        NoShotReason.remoteControlRestricted =>
          '请在相机菜单里解除遥控拍摄的限制后重试。',
        NoShotReason.disabledByCamera =>
          '请在相机上退出回放或菜单等状态后再试。',
        NoShotReason.cameraRecording =>
          '录像中机身不会拍静态照片，请先停止录像（点录像键）再拍。',
        NoShotReason.noStorage =>
          '请检查存储卡是否已满，或相机是否仍处于录像模式。',
        NoShotReason.unknown =>
          '请确认相机确实处于可拍摄状态（有快门声、回放里能看到新照片）后重试。',
      };

  String _kb(int bytes) {
    final kb = bytes / 1024;
    return kb >= 1024
        ? '${(kb / 1024).toStringAsFixed(1)} MB'
        : '${kb.round()} KB';
  }

  void _notify() {
    if (_disposed || !hasListeners) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
