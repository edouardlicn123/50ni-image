import '../packet/packets.dart';

/// Failure during a shooting / control sequence, with a user-presentable hint.
class CaptureException implements Exception {
  CaptureException(
    this.stage,
    this.message, {
    this.code,
    this.hint,
  });

  /// Which step failed, e.g. `S2 全按` or `录像状态确认(0xD21D)`.
  final String stage;

  /// Short technical description (response name/code or timeout text).
  final String message;

  /// PTP / Sony response code when the camera rejected the request.
  final int? code;

  /// Actionable troubleshooting hint shown to the user.
  final String? hint;

  String get responseName => code == null ? '' : responseCodeName(code!);

  @override
  String toString() {
    final buffer = StringBuffer('$stage：$message');
    if (hint != null && hint!.isNotEmpty) {
      buffer.write('（$hint）');
    }
    return buffer.toString();
  }
}

/// Maps a PTP/Sony response code (or `null` for timeout/transport) to a short
/// troubleshooting hint. [context] names the UI action, e.g. `快门全按`.
String captureFailureHint(int? code, {String? context}) {
  final subject = context ?? '操作';
  if (code == null) {
    return '$subject未收到相机响应：确认手机仍连接相机热点、相机未休眠，然后重试。';
  }
  return switch (code) {
    0x2003 => '相机会话未打开：请重新连接相机。',
    0x2005 => '相机不支持$subject（OperationNotSupported）：确认相机固件与当前模式。',
    0x200F => '相机拒绝$subject（AccessDenied）：当前拍摄模式或相机状态不允许'
        '（录像需切到视频档，并确认已插入存储卡）。',
    0x2013 => '存储卡不可用（StoreNotAvailable）：请插入存储卡并确认可用。',
    0x2017 || 0x2019 => '相机忙（DeviceBusy）：可能正在对焦/写入/录像，稍后再试。',
    0x201D => '$subject参数不被接受（InvalidParameter）：当前模式可能不支持该值。',
    0xA803 => '值不被相机接受（InvalidObjectPropValue）：检查当前拍摄模式与可选范围。',
    _ => '$subject失败：相机返回 0x${code.toRadixString(16).padLeft(4, '0')}'
        '（${responseCodeName(code)}）。',
  };
}
