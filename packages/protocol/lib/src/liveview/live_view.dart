import 'dart:typed_data';

import '../packet/frame.dart';
import '../packet/packets.dart';

/// Object handle used by PTP `GetObject (0x1009)` to fetch one LiveView frame.
const int liveViewObjectHandle = 0xFFFFC002;

/// One decoded LiveView JPEG frame.
///
/// [jpeg] is a zero-copy view into the original payload whenever possible
/// (see [extractLiveViewFrame]), so high-frequency polling avoids copying
/// ~100 KB per frame.
class LiveViewFrame {
  LiveViewFrame({
    required this.jpeg,
    required this.headerSize,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  /// Raw JPEG bytes (SOI `FF D8 FF` … EOI `FF D9`), ready for image decoding.
  final Uint8List jpeg;

  /// Number of header bytes before the JPEG (`0` = direct SOI, `8`/`16` =
  /// Sony header, or the scanned SOI offset as a fallback).
  final int headerSize;

  /// When the frame was extracted.
  final DateTime timestamp;
}

/// Extracts the JPEG slice from a LiveView payload using three tolerant
/// strategies in order (protocol facts documented in `docs/spec/07` §1.1–1.2):
///
/// 1. Payload begins with JPEG SOI `FF D8 FF` (offset 0);
/// 2. Sony frame header: first two little-endian `u32` values are
///    `jpegOffset` and `jpegSize` (the 16-byte HTTP/GetObject header carries
///    two more `u32` fields for focalFrameInfo; the 8-byte variant is also
///    accepted), validated against bounds and checked for SOI at `jpegOffset`;
/// 3. Fallback: scan for SOI `FF D8 FF` and trailing EOI `FF D9`.
///
/// Throws [ProtocolFormatException] when no JPEG can be found.
LiveViewFrame extractLiveViewFrame(
  Uint8List payload, {
  DateTime? timestamp,
}) {
  if (payload.length < 4) {
    throw ProtocolFormatException('LiveView payload too short');
  }

  // 1. Direct SOI at offset 0.
  if (_hasSoi(payload, 0)) {
    final end = _findEoi(payload, 3);
    final length = end < 0 ? payload.length : end + 2;
    return LiveViewFrame(
      jpeg: Uint8List.sublistView(payload, 0, length),
      headerSize: 0,
      timestamp: timestamp,
    );
  }

  // 2. Sony header: u32 jpegOffset + u32 jpegSize (+ optional focal info).
  final reader = ByteReader(payload);
  final offset = reader.u32('jpegOffset');
  final size = reader.u32('jpegSize');
  if (offset >= 8 &&
      size >= 4 &&
      offset <= payload.length &&
      size <= payload.length - offset &&
      _hasSoi(payload, offset)) {
    return LiveViewFrame(
      jpeg: Uint8List.sublistView(payload, offset, offset + size),
      headerSize: offset,
      timestamp: timestamp,
    );
  }

  // 3. Last-resort SOI/EOI scan.
  final soi = _findSoi(payload);
  if (soi >= 0) {
    final end = _findEoi(payload, soi + 3);
    final length = end < 0 ? payload.length : end + 2;
    return LiveViewFrame(
      jpeg: Uint8List.sublistView(payload, soi, length),
      headerSize: soi,
      timestamp: timestamp,
    );
  }

  throw ProtocolFormatException('LiveView payload contains no JPEG SOI');
}

/// Convenience returning only the JPEG bytes.
Uint8List extractLiveViewJpeg(Uint8List payload) =>
    extractLiveViewFrame(payload).jpeg;

bool _hasSoi(List<int> bytes, int offset) =>
    offset + 3 <= bytes.length &&
    bytes[offset] == 0xFF &&
    bytes[offset + 1] == 0xD8 &&
    bytes[offset + 2] == 0xFF;

int _findSoi(List<int> bytes) {
  for (var i = 0; i + 3 <= bytes.length; i++) {
    if (_hasSoi(bytes, i)) return i;
  }
  return -1;
}

int _findEoi(List<int> bytes, int from) {
  for (var i = from; i + 2 <= bytes.length; i++) {
    if (bytes[i] == 0xFF && bytes[i + 1] == 0xD9) return i;
  }
  return -1;
}
