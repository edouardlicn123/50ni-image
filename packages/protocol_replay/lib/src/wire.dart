import 'dart:typed_data';

import 'errors.dart';

/// Size of the PTP/IP packet header (length + packet type, both little-endian).
const int ptpIpHeaderLength = 8;

/// Upper bound for a single frame while parsing client bytes (defensive).
const int maxPtpIpFrameLength = 64 * 1024 * 1024;

/// Builds one wire packet: 8-byte header followed by [payload].
Uint8List encodePtpIpFrame(int type, Uint8List payload) {
  final out = Uint8List(ptpIpHeaderLength + payload.length);
  final header = ByteData.sublistView(out, 0, ptpIpHeaderLength);
  header.setUint32(0, out.length, Endian.little);
  header.setUint32(4, type, Endian.little);
  out.setRange(ptpIpHeaderLength, out.length, payload);
  return out;
}

/// A decoded wire packet (header stripped).
class PtpIpFrame {
  const PtpIpFrame(this.type, this.payload);

  final int type;
  final Uint8List payload;
}

/// Incrementally splits a client byte stream into PTP/IP frames.
///
/// Handles both TCP fragmentation (one frame spread over several chunks) and
/// coalescing (several frames in one chunk).
class PtpIpFrameDecoder {
  final List<int> _buffer = <int>[];

  /// Feeds [chunk] and returns every frame completed by it, in order.
  List<PtpIpFrame> add(List<int> chunk) {
    _buffer.addAll(chunk);
    final frames = <PtpIpFrame>[];
    var offset = 0;
    while (_buffer.length - offset >= ptpIpHeaderLength) {
      final length = readUint32Le(_buffer, offset);
      final type = readUint32Le(_buffer, offset + 4);
      if (length < ptpIpHeaderLength) {
        throw ReplayException(
          'invalid PTP/IP frame length $length (packet type $type)',
        );
      }
      if (length > maxPtpIpFrameLength) {
        throw ReplayException(
          'PTP/IP frame length $length exceeds limit $maxPtpIpFrameLength',
        );
      }
      if (_buffer.length - offset < length) {
        break;
      }
      final payload = Uint8List.fromList(
        _buffer.sublist(offset + ptpIpHeaderLength, offset + length),
      );
      frames.add(PtpIpFrame(type, payload));
      offset += length;
    }
    if (offset > 0) {
      _buffer.removeRange(0, offset);
    }
    return frames;
  }

  /// True when bytes of an incomplete frame are buffered.
  bool get hasPartialFrame => _buffer.isNotEmpty;
}

/// Human-readable packet type name (for error messages).
String ptpIpTypeName(int type) {
  return switch (type) {
    1 => 'InitCommandRequest',
    2 => 'InitCommandAck',
    3 => 'InitEventRequest',
    4 => 'InitEventAck',
    5 => 'InitFail',
    6 => 'OperationRequest',
    7 => 'OperationResponse',
    8 => 'Event',
    9 => 'StartData',
    10 => 'Data',
    11 => 'Cancel',
    12 => 'EndData',
    13 => 'ProbeRequest',
    14 => 'ProbeResponse',
    _ => 'Unknown($type)',
  };
}

int readUint32Le(List<int> bytes, int offset) =>
    bytes[offset] |
    (bytes[offset + 1] << 8) |
    (bytes[offset + 2] << 16) |
    (bytes[offset + 3] << 24);
