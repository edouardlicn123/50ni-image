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
  })  : shooting = shooting ??
            ShootingController(
              session,
              onLog: (line) => debugPrint('[cap] $line'),
            ),
        recording = recording ?? RecordingController(session),
        editor = editor ?? PropertyEditor(session);

  final CaptureSession session;
  final ShootingController shooting;
  final RecordingController recording;
  final PropertyEditor editor;

  bool _capturing = false;
  bool _recordingBusy = false;
  bool _captureFailed = false;
  bool _recordingFailed = false;
  bool _disposed = false;
  PostViewResult? _postView;
  String? _captureMessage;
  String? _recordingMessage;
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
      final result = await shooting.captureStill();
      _postView = result.postView;
      if (result.postViewError != null) {
        _captureFailed = true;
        _captureMessage = '已拍摄，但预览获取失败：${result.postViewError}';
      } else if (result.postView != null) {
        _captureFailed = false;
        _captureMessage = '已拍摄 · 预览 ${_kb(result.postView!.jpeg.length)}';
      } else {
        _captureFailed = false;
        _captureMessage = '已拍摄';
      }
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
      final change = await recording.toggle();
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
