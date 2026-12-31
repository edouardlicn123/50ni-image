/// Why the camera accepted the shutter commands but produced no file.
///
/// The shutter transactions always answer `0x2001 OK`: that only proves the
/// body parsed the command, not that it actuated the shutter. The camera-side
/// state (`0xD213`, `0xD295`, `0xD264`, `0xD21A`) is what separates "the body
/// refused to act" from "the body acted but the preview never showed up".
enum NoShotReason {
  /// `0xD213 focusIndication` never reported a locked focus.
  notFocused,

  /// `0xD295 contentsTransferEnableStatus` was `1`: the body was importing
  /// images from the connected device, which disables the shutter release.
  contentsTransferMode,

  /// `0xD264 remoteControlRestrictionStatus` was not zero: the body restricts
  /// remote shooting.
  remoteControlRestricted,

  /// `0xD21A disableIndication` was not zero: the body disabled the
  /// operation (for example it is in playback or in a menu).
  disabledByCamera,

  /// `0xD21D movieRecordingState` was not zero: the body was recording and
  /// does not release the still shutter while a movie is running.
  cameraRecording,

  /// `0xD249 mediaSlot1RemainingNumberShots` was zero: the body reports
  /// no still slot left (card full, or the body is not in a still mode).
  noStorage,

  /// The camera state looked normal; the reason stays unknown.
  unknown,
}

/// Camera-side explanation of a shot that never produced a file.
class NoShotDiagnosis {
  const NoShotDiagnosis({
    required this.reason,
    required this.details,
    this.repaired = false,
  });

  /// The most likely cause.
  final NoShotReason reason;

  /// Raw property values behind [reason], for the log line and the UI text.
  final String details;

  /// Whether the app already tried to repair the state before shooting.
  final bool repaired;

  /// Short Chinese label for the reason.
  String get label => switch (reason) {
        NoShotReason.notFocused => '相机未确认合焦',
        NoShotReason.contentsTransferMode => '相机处于「导入影像」状态（机身禁用快门）',
        NoShotReason.remoteControlRestricted => '机身限制了遥控拍摄',
        NoShotReason.disabledByCamera => '机身禁用了本次操作',
        NoShotReason.cameraRecording => '相机正在录像（机身不会拍静态照片）',
        NoShotReason.noStorage => '相机报告可拍张数为 0',
        NoShotReason.unknown => '原因未确认',
      };
}

/// Builds a [NoShotDiagnosis] from the camera-side state.
///
/// Every value is optional: a camera that does not report a property simply
/// leaves the corresponding check out. The order matters — content transfer
/// mode disables the shutter outright, so it wins over the focus hint.
NoShotDiagnosis diagnoseNoShot({
  int? focus,
  int? focusMode,
  int? exposureProgram,
  int? recording,
  int? contentsTransfer,
  int? remoteRestriction,
  int? disable,
  int? remainingShots,
  String extra = '',
  bool repaired = false,
}) {
  final parts = <String>[
    if (focus != null) '合焦=0x${focus.toRadixString(16)}',
    if (focusMode != null) '对焦模式=0x${focusMode.toRadixString(16)}',
    if (exposureProgram != null)
      '拍摄模式=0x${exposureProgram.toRadixString(16)}',
    if (recording != null) '录像状态=0x${recording.toRadixString(16)}',
    if (contentsTransfer != null)
      '内容传送=0x${contentsTransfer.toRadixString(16)}',
    if (remoteRestriction != null)
      '遥控限制=0x${remoteRestriction.toRadixString(16)}',
    if (disable != null) '机身禁用=0x${disable.toRadixString(16)}',
    if (remainingShots != null) '可拍张数=$remainingShots',
    if (extra.isNotEmpty) extra,
  ];
  final details =
      parts.isEmpty ? '相机未报告相关状态' : parts.join('、');

  final NoShotReason reason;
  if (contentsTransfer == 1) {
    reason = NoShotReason.contentsTransferMode;
  } else if (recording != null && recording != 0) {
    reason = NoShotReason.cameraRecording;
  } else if (remoteRestriction != null && remoteRestriction != 0) {
    reason = NoShotReason.remoteControlRestricted;
  } else if (disable != null && disable != 0) {
    reason = NoShotReason.disabledByCamera;
  } else if (remainingShots != null && remainingShots == 0) {
    reason = NoShotReason.noStorage;
  } else if (focus != null && !_focusLockedValues.contains(focus)) {
    reason = NoShotReason.notFocused;
  } else {
    reason = NoShotReason.unknown;
  }
  return NoShotDiagnosis(
    reason: reason,
    details: details,
    repaired: repaired,
  );
}

/// `0xD213` values that mean the lens is focused (official enum: 2 = AF-S
/// focussed and locked, 5 = AF-C tracking, 6 = AF-C focussed).
const Set<int> _focusLockedValues = <int>{2, 5, 6};
