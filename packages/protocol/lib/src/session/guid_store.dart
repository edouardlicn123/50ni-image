import 'dart:typed_data';

/// Length of a PTP/IP initiator GUID in bytes.
const int guidLength = 16;

/// Persistence boundary for the 16-byte initiator GUID (`docs/spec/02` §2.1).
///
/// The protocol package has no storage dependency; the app supplies an
/// adapter (Android `SharedPreferences` via `camera_platform`) and tests use
/// [MemoryGuidStore].
abstract interface class GuidStore {
  /// Returns the stored GUID, or `null` when nothing has been saved yet.
  Future<Uint8List?> read();

  /// Persists [guid]; must be exactly [guidLength] bytes.
  Future<void> write(Uint8List guid);

  /// Removes the stored GUID (user explicitly resets pairing identity).
  Future<void> delete();
}

/// In-memory [GuidStore] for tests and as a fallback when no platform
/// storage is available.
class MemoryGuidStore implements GuidStore {
  MemoryGuidStore([Uint8List? initial]) {
    if (initial != null) {
      _value = _copy(initial);
    }
  }

  Uint8List? _value;

  @override
  Future<Uint8List?> read() async {
    final value = _value;
    return value == null ? null : _copy(value);
  }

  @override
  Future<void> write(Uint8List guid) async {
    if (guid.length != guidLength) {
      throw ArgumentError.value(
        guid.length,
        'guid',
        'GUID must be $guidLength bytes',
      );
    }
    _value = _copy(guid);
  }

  @override
  Future<void> delete() async {
    _value = null;
  }

  static Uint8List _copy(Uint8List bytes) => Uint8List.fromList(bytes);
}

/// Parses a 32-character hex GUID into 16 bytes.
///
/// Accepts uppercase/lowercase, optional `0x` prefix, hyphens and braces.
/// Returns `null` when [text] is not a valid 16-byte GUID.
Uint8List? parseGuidHex(String? text) {
  if (text == null) return null;
  var cleaned = text.trim();
  if (cleaned.startsWith('{') && cleaned.endsWith('}')) {
    cleaned = cleaned.substring(1, cleaned.length - 1);
  }
  if (cleaned.startsWith('0x') || cleaned.startsWith('0X')) {
    cleaned = cleaned.substring(2);
  }
  cleaned = cleaned.replaceAll('-', '').replaceAll(' ', '');
  if (cleaned.length != guidLength * 2) return null;
  if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(cleaned)) return null;
  final out = Uint8List(guidLength);
  for (var i = 0; i < guidLength; i++) {
    out[i] = int.parse(cleaned.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

/// Masks a hex GUID for logs: keeps the first and last 4 hex digits.
///
/// The full GUID is never written to logs (`IMPLEMENTATION_PLAN.md` 日志约定).
String maskGuidHex(String hex) {
  final cleaned = hex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
  if (cleaned.length <= 8) return '…';
  return '${cleaned.substring(0, 4)}…${cleaned.substring(cleaned.length - 4)}';
}

/// Masks raw GUID bytes for logs.
String maskGuid(List<int> guid) => maskGuidHex(
      guid.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
    );
