import '../liveview/camera_status.dart';
import '../model/device_property_code.dart';
import '../sdio/property_codec.dart';
import '../session/camera_session.dart';
import '../transaction/transaction_engine.dart';
import 'capture_exception.dart';
import 'property_watcher.dart';
import 'capture_session.dart';

/// One selectable value of a device property.
class PropertyOption {
  const PropertyOption({required this.value, required this.label});

  /// Raw value to send via `SDIO_SetExtDevicePropValue (0x9205)`.
  final Object value;

  /// Human-readable label derived from [formatPropertyValue].
  final String label;

  @override
  String toString() => '$label ($value)';
}

/// Capability-driven description of one camera parameter for a control panel.
class PropertyControl {
  const PropertyControl({
    required this.code,
    required this.name,
    required this.dataType,
    required this.currentValue,
    required this.currentLabel,
    required this.options,
    required this.writeBlockReason,
  });

  final int code;
  final String name;
  final PropertyDataType dataType;
  final Object? currentValue;
  final String currentLabel;

  /// Values the camera reports as selectable (Enumeration set list or Range
  /// expanded with a 256-entry guard).
  final List<PropertyOption> options;

  /// Non-null when the camera reports the property as not writable right now.
  final String? writeBlockReason;

  bool get isWritable => writeBlockReason == null;

  /// Builds a control description from [properties]; returns `null` when the
  /// camera did not report [code].
  static PropertyControl? describe(DevicePropertySet properties, int code) {
    final record = properties[code];
    if (record == null) return null;
    final options = <PropertyOption>[
      for (final value in record.selectableValues)
        PropertyOption(
          value: value,
          label: formatPropertyValue(code, value),
        ),
    ];
    return PropertyControl(
      code: code,
      name: record.name,
      dataType: record.dataType,
      currentValue: record.currentValue,
      currentLabel: formatPropertyValue(code, record.currentValue),
      options: options,
      writeBlockReason: record.writeBlockReason,
    );
  }
}

/// Result of a validated property write attempt.
class PropertyWriteResult {
  const PropertyWriteResult({
    required this.ok,
    required this.confirmed,
    this.responseCode,
    this.currentValue,
    this.message,
    this.hint,
  });

  /// Camera accepted the `0x9205` write.
  final bool ok;

  /// A later `0x9209 [1]` refresh reported the requested value back.
  final bool confirmed;

  final int? responseCode;
  final Object? currentValue;

  /// Error or warning text (for example when the write was accepted but not
  /// confirmed in time).
  final String? message;
  final String? hint;

  @override
  String toString() => 'PropertyWriteResult(ok: $ok, confirmed: $confirmed, '
      'code: $responseCode, message: $message)';
}

/// M4-3 parameter panel helper: capability probe, option listing and
/// read-modify-write with validation + event-driven confirmation.
class PropertyEditor {
  PropertyEditor(
    this.session, {
    this.pollInterval = const Duration(milliseconds: 200),
  });

  final CaptureSession session;
  final Duration pollInterval;

  /// Describes [code] using the current cached property table, or `null` when
  /// the camera does not report it.
  PropertyControl? describe(int code) =>
      PropertyControl.describe(session.properties, code);

  /// Validates [value] against the current property record (capability,
  /// data type, Range / Enumeration) and returns the block reason or `null`.
  String? validate(int code, Object value) {
    final record = session.properties[code];
    if (record == null) {
      return '相机未上报属性 0x${code.toRadixString(16).padLeft(4, '0')}';
    }
    return record.validateWrite(value);
  }

  /// Writes [value] to [code] after validation and, when [confirm] is true,
  /// waits for `0x9209 [1]` to report the new value back.
  ///
  /// A write accepted by the camera but not confirmed within
  /// [confirmTimeout] returns `ok: true, confirmed: false` with a warning.
  Future<PropertyWriteResult> write(
    int code,
    Object value, {
    bool confirm = true,
    Duration confirmTimeout = const Duration(seconds: 2),
  }) async {
    final record = session.properties[code];
    if (record == null) {
      return PropertyWriteResult(
        ok: false,
        confirmed: false,
        message: '相机未上报属性 0x${code.toRadixString(16).padLeft(4, '0')}',
        hint: '当前固件或拍摄模式下该属性不可用。',
      );
    }
    final reason = record.validateWrite(value);
    if (reason != null) {
      return PropertyWriteResult(
        ok: false,
        confirmed: false,
        currentValue: record.currentValue,
        message: reason,
        hint: '请检查当前拍摄模式与相机上报的可选值/范围。',
      );
    }

    TransactionResult tx;
    try {
      tx = await session.setProperty(code, value);
    } on SessionException catch (e) {
      return PropertyWriteResult(
        ok: false,
        confirmed: false,
        responseCode: e.code,
        message: e.message,
        hint: captureFailureHint(e.code, context: '属性写入'),
      );
    } on TransactionException catch (e) {
      return PropertyWriteResult(
        ok: false,
        confirmed: false,
        responseCode: e.code,
        message: e.message,
        hint: captureFailureHint(e.code, context: '属性写入'),
      );
    }
    if (!tx.isOk) {
      return PropertyWriteResult(
        ok: false,
        confirmed: false,
        responseCode: tx.responseCode,
        message: '${tx.responseName}'
            '（0x${tx.responseCode.toRadixString(16).padLeft(4, '0')}）',
        hint: captureFailureHint(tx.responseCode, context: '属性写入'),
      );
    }
    if (!confirm) {
      return PropertyWriteResult(
        ok: true,
        confirmed: false,
        responseCode: tx.responseCode,
        currentValue: value,
      );
    }

    try {
      final props =
          await PropertyWatcher(session, pollInterval: pollInterval).waitFor(
        predicate: (properties) =>
            _valuesEqual(properties[code]?.currentValue, value),
        timeout: confirmTimeout,
        stage: '属性写入确认',
        timeoutHint: '相机已接受写入，但未在 '
            '${confirmTimeout.inMilliseconds}ms 内回报新值：'
            '可能受当前拍摄模式限制，稍后刷新再看。',
      );
      return PropertyWriteResult(
        ok: true,
        confirmed: true,
        responseCode: tx.responseCode,
        currentValue: props[code]?.currentValue,
      );
    } on CaptureException catch (e) {
      return PropertyWriteResult(
        ok: true,
        confirmed: false,
        responseCode: tx.responseCode,
        currentValue: value,
        message: e.message,
        hint: e.hint,
      );
    } on SessionException catch (e) {
      return PropertyWriteResult(
        ok: true,
        confirmed: false,
        responseCode: tx.responseCode,
        message: e.message,
        hint: captureFailureHint(e.code, context: '属性写入确认'),
      );
    }
  }
}

bool _valuesEqual(Object? a, Object? b) {
  if (a == b) return true;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
  }
  return false;
}

/// Formats a raw property value for the A7C parameters covered by M4.
///
/// Formatters reuse the same conventions as [CameraStatus]. Focus mode / AF
/// area labels come from the Sony enum ranges documented in the external
/// reference notes; values outside those ranges fall back to hex
/// (`0x....`), and A7C-specific values need hardware confirmation.
String formatPropertyValue(int code, Object? value) {
  if (value == null || value is String || value is List) {
    return value?.toString() ?? '—';
  }
  final raw = value is int ? value : null;
  if (raw == null) return value.toString();
  switch (code) {
    case DevicePropCode.fNumber:
      return 'F${(raw / 100).toStringAsFixed(1)}';
    case DevicePropCode.shutterSpeed:
      return CameraStatus.formatShutterSpeed(raw);
    case DevicePropCode.isoSensitivity:
      return _formatIso(raw);
    case DevicePropCode.exposureBiasCompensation:
      return '${(raw / 1000).toStringAsFixed(1)} EV';
    case DevicePropCode.whiteBalance:
      return raw == 2 ? 'AWB' : 'WB $raw';
    case DevicePropCode.exposureProgramMode:
      return CameraStatus.formatExposureProgram(raw);
    case DevicePropCode.focusMode:
      return _formatFocusMode(raw);
    case DevicePropCode.focusArea:
      return _formatFocusArea(raw);
    default:
      return raw.toString();
  }
}

String _formatIso(int raw) {
  final base = raw & 0xFFFFFF;
  if (base == 0xFFFFFF) return 'AUTO';
  return 'ISO $base';
}

const Map<int, String> _focusModeLabels = <int, String>{
  1: 'MF',
  2: 'AF-S',
  3: 'AF-A',
  4: 'AF-C',
  6: 'DMF',
};

String _formatFocusMode(int raw) {
  final base = raw & 0x7FFF;
  final label = _focusModeLabels[base];
  return label ?? '0x${raw.toRadixString(16).padLeft(4, '0')}';
}

const Map<int, String> _focusAreaLabels = <int, String>{
  0x0001: 'Wide',
  0x0002: 'Zone',
  0x0003: 'Center',
  0x0004: 'Spot S',
  0x0005: 'Spot M',
  0x0006: 'Spot L',
  0x0007: 'Expand Spot',
  0x0008: 'Tracking',
  0x0101: 'Track: Wide',
  0x0102: 'Track: Zone',
  0x0103: 'Track: Center',
  0x0104: 'Track: Spot S',
  0x0105: 'Track: Spot M',
  0x0106: 'Track: Spot L',
  0x0107: 'Track: Expand',
};

String _formatFocusArea(int raw) {
  final base = raw & 0x7FFF;
  final label = _focusAreaLabels[base];
  return label ?? '0x${raw.toRadixString(16).padLeft(4, '0')}';
}
