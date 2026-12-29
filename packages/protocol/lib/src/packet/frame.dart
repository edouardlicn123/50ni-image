import 'dart:typed_data';

/// PTP/IP packet type codes (ISO 15740) as observed on Sony cameras.
abstract final class PacketType {
  static const int initCommandRequest = 1;
  static const int initCommandAck = 2;
  static const int initEventRequest = 3;
  static const int initEventAck = 4;
  static const int initFail = 5;
  static const int operationRequest = 6;
  static const int operationResponse = 7;
  static const int event = 8;
  static const int startData = 9;
  static const int data = 10;
  static const int cancel = 11;
  static const int endData = 12;
  static const int probeRequest = 13;
  static const int probeResponse = 14;
}

/// Human-readable packet type name.
String packetTypeName(int type) => switch (type) {
      PacketType.initCommandRequest => 'InitCommandRequest',
      PacketType.initCommandAck => 'InitCommandAck',
      PacketType.initEventRequest => 'InitEventRequest',
      PacketType.initEventAck => 'InitEventAck',
      PacketType.initFail => 'InitFail',
      PacketType.operationRequest => 'OperationRequest',
      PacketType.operationResponse => 'OperationResponse',
      PacketType.event => 'Event',
      PacketType.startData => 'StartData',
      PacketType.data => 'Data',
      PacketType.cancel => 'Cancel',
      PacketType.endData => 'EndData',
      PacketType.probeRequest => 'ProbeRequest',
      PacketType.probeResponse => 'ProbeResponse',
      _ => 'Unknown($type)',
    };

/// Error thrown when a PTP/IP frame or payload cannot be decoded.
class ProtocolFormatException implements FormatException {
  ProtocolFormatException(this.message, {this.offset});

  @override
  final String message;

  @override
  final int? offset;

  @override
  get source => null;

  @override
  String toString() =>
      'ProtocolFormatException: $message${offset == null ? '' : ' (at $offset)'}';
}

/// Size of the PTP/IP packet header (length + packet type, both little-endian).
const int ptpIpHeaderLength = 8;

/// Defensive upper bound for a single incoming frame.
const int maxPtpIpFrameLength = 16 * 1024 * 1024;

/// One decoded wire packet (header stripped).
class PtpIpFrame {
  const PtpIpFrame(this.type, this.payload);

  final int type;
  final Uint8List payload;
}

/// Builds one wire packet: 8-byte header followed by [payload].
Uint8List encodeFrame(int type, List<int> payload) {
  final out = Uint8List(ptpIpHeaderLength + payload.length);
  final header = ByteData.sublistView(out, 0, ptpIpHeaderLength);
  header.setUint32(0, out.length, Endian.little);
  header.setUint32(4, type, Endian.little);
  out.setRange(ptpIpHeaderLength, out.length, payload);
  return out;
}

/// Incrementally splits a byte stream into PTP/IP frames.
///
/// Handles TCP fragmentation (one frame split over several chunks) and
/// coalescing (several frames in one chunk).
class PtpIpFrameDecoder {
  final List<int> _buffer = <int>[];

  /// Feeds [chunk] and returns every frame completed by it, in order.
  List<PtpIpFrame> add(List<int> chunk) {
    _buffer.addAll(chunk);
    final frames = <PtpIpFrame>[];
    var offset = 0;
    while (_buffer.length - offset >= ptpIpHeaderLength) {
      final length = _readUint32(_buffer, offset);
      final type = _readUint32(_buffer, offset + 4);
      if (length < ptpIpHeaderLength) {
        throw ProtocolFormatException(
          'invalid PTP/IP frame length $length (packet type $type)',
          offset: offset,
        );
      }
      if (length > maxPtpIpFrameLength) {
        throw ProtocolFormatException(
          'PTP/IP frame length $length exceeds limit $maxPtpIpFrameLength',
          offset: offset,
        );
      }
      if (_buffer.length - offset < length) break;
      final payload = Uint8List.fromList(
        _buffer.sublist(offset + ptpIpHeaderLength, offset + length),
      );
      frames.add(PtpIpFrame(type, payload));
      offset += length;
    }
    if (offset > 0) _buffer.removeRange(0, offset);
    return frames;
  }

  /// True when bytes of an incomplete frame are buffered.
  bool get hasPartialFrame => _buffer.isNotEmpty;

  /// Drops buffered bytes (for example after a reconnect).
  void reset() => _buffer.clear();
}

int _readUint32(List<int> bytes, int offset) =>
    bytes[offset] |
    (bytes[offset + 1] << 8) |
    (bytes[offset + 2] << 16) |
    (bytes[offset + 3] << 24);
