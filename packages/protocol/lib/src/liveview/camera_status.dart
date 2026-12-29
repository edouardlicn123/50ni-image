import '../model/device_property_code.dart';
import '../sdio/property_codec.dart';

/// Read-only camera status snapshot derived from the `0x9209` property table
/// (M3-2). Values are capability-driven: absent properties stay `null` and
/// render as `—` in the UI.
///
/// Numeric scaling follows the A7C 2.03 real-device dump
/// (`packages/protocol/test/fixtures/a7c_2.03_properties.bin`); exposure-mode
/// extended codes from other Sony bodies are shown as raw hex rather than
/// guessed (see `docs/REFERENCE_PROJECTS.md` §1.2 #8).
class CameraStatus {
  const CameraStatus({
    this.batteryRemaining,
    this.batteryLevel,
    this.remainingShots,
    this.exposureProgram,
    this.iso,
    this.fNumber,
    this.shutterSpeed,
    this.exposureBias,
    this.whiteBalance,
    this.liveViewStatus,
    this.liveViewUrl,
    this.movieRecordingState,
    this.stillCaptureMode,
  });

  factory CameraStatus.fromProperties(DevicePropertySet props) => CameraStatus(
        batteryRemaining: props.intValue(DevicePropCode.batteryRemaining),
        batteryLevel: props.intValue(DevicePropCode.batteryLevelIndicator),
        remainingShots:
            props.intValue(DevicePropCode.mediaSlot1RemainingNumberShots),
        exposureProgram:
            props.intValue(DevicePropCode.exposureProgramMode),
        iso: props.intValue(DevicePropCode.isoSensitivity),
        fNumber: props.intValue(DevicePropCode.fNumber),
        shutterSpeed: props.intValue(DevicePropCode.shutterSpeed),
        exposureBias:
            props.intValue(DevicePropCode.exposureBiasCompensation),
        whiteBalance: props.intValue(DevicePropCode.whiteBalance),
        liveViewStatus: props.intValue(DevicePropCode.liveViewStatus),
        liveViewUrl: props.stringValue(DevicePropCode.liveViewUrl),
        movieRecordingState:
            props.intValue(DevicePropCode.movieRecordingState),
        stillCaptureMode: props.intValue(DevicePropCode.stillCaptureMode),
      );

  /// `0xD218` battery percentage (A7C 2.03 range -1..100).
  final int? batteryRemaining;
  /// `0xD20E` battery level indicator code.
  final int? batteryLevel;
  /// `0xD249` remaining shots on slot 1.
  final int? remainingShots;
  /// `0x500E` exposure program mode (1=M, 2=P, 3=A, 4=S on A7C 2.03).
  final int? exposureProgram;
  /// `0xD21E` ISO sensitivity (`0xFFFFFF` = Auto).
  final int? iso;
  /// `0x5007` F-number scaled by 100 (280 = f/2.8).
  final int? fNumber;
  /// `0xD20D` shutter speed as `(numerator << 16) | denominator` seconds.
  final int? shutterSpeed;
  /// `0x5010` exposure bias in 1/1000 EV.
  final int? exposureBias;
  /// `0x5005` white balance code (`2` = AWB).
  final int? whiteBalance;
  /// `0xD221` LiveView status (`1` = enabled).
  final int? liveViewStatus;
  /// `0xD278` HTTP LiveView URL (not required for PTP polling).
  final String? liveViewUrl;
  /// `0xD21D` movie recording state (A7C: `Range 0..2`, `DispOnly`).
  final int? movieRecordingState;
  /// `0x5013` still capture mode.
  final int? stillCaptureMode;

  bool get isLiveViewEnabled => liveViewStatus == 1;

  String get batteryLabel =>
      batteryRemaining == null ? '—' : '$batteryRemaining%';

  String get remainingShotsLabel => remainingShots == null ? '—' : '$remainingShots';

  String get exposureModeLabel => formatExposureProgram(exposureProgram);

  String get isoLabel {
    if (iso == null) return '—';
    final value = iso! & 0xFFFFFF;
    return value == 0xFFFFFF ? 'AUTO' : 'ISO $value';
  }

  String get fNumberLabel =>
      fNumber == null ? '—' : 'F${(fNumber! / 100).toStringAsFixed(1)}';

  String get shutterLabel => formatShutterSpeed(shutterSpeed);

  String get exposureBiasLabel => exposureBias == null
      ? '—'
      : '${(exposureBias! / 1000).toStringAsFixed(1)} EV';

  String get whiteBalanceLabel =>
      whiteBalance == null ? '—' : (whiteBalance == 2 ? 'AWB' : 'WB $whiteBalance');

  /// Human-readable exposure program (A7C 2.03 measured values 1–4).
  /// Unknown / extended codes are shown as raw hex to avoid cross-body guesses.
  static String formatExposureProgram(int? code) => switch (code) {
        null => '—',
        1 => 'M',
        2 => 'P',
        3 => 'A',
        4 => 'S',
        _ => '0x${code.toRadixString(16).toUpperCase().padLeft(4, '0')}',
      };

  /// Decodes `(num << 16) | den` seconds, e.g. `0x000100FA` → `1/250s`,
  /// `0x012C000A` → `30s`. `0` = BULB, `0xFFFFFF` / `0x00FFFFFF` = AUTO.
  static String formatShutterSpeed(int? raw) {
    if (raw == null) return '—';
    if (raw == 0) return 'BULB';
    if (raw == 0xFFFFFF || raw == 0x00FFFFFF) return 'AUTO';
    final num = raw >> 16;
    final den = raw & 0xFFFF;
    if (den == 0) return '0x${raw.toRadixString(16).toUpperCase()}';
    if (num == 1) return '1/$den s';
    if (den == 10 && num % 10 == 0) return '${num ~/ 10} s';
    return '$num/$den s';
  }
}
