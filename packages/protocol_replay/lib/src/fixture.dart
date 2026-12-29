import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'errors.dart';
import 'wire.dart';

/// Fixture format identifier stored in the header record.
const String fixtureFormat = '50ni-fixture';

/// Current fixture format version.
const int fixtureVersion = 1;

/// Header record of a JSONL fixture (first line).
class FixtureHeader {
  const FixtureHeader({
    required this.format,
    required this.version,
    required this.name,
    required this.synthetic,
    required this.packets,
    required this.channels,
    required this.extra,
  });

  final String format;
  final int version;
  final String name;
  final bool synthetic;
  final int packets;
  final Map<String, int> channels;
  final Map<String, Object?> extra;
}

/// One recorded PTP/IP packet (`kind = "packet"`).
class FixturePacket {
  FixturePacket._({
    required this.seq,
    required this.t,
    required this.conn,
    required this.dir,
    required this.type,
    required this.len,
    required this.payloadLen,
    required this.trunc,
    required this.payload,
    required this.extra,
  });

  /// Global 1-based sequence number, in capture time order.
  final int seq;

  /// Seconds since the first PTP/IP packet of the capture.
  final double t;

  /// Logical channel: `cmd`, `event`, or a suffixed variant such as `cmd-2`.
  final String conn;

  /// `c2s` (client to camera) or `s2c` (camera to client).
  final String dir;

  /// PTP/IP packet type, 1..14.
  final int type;

  /// Full wire length including the 8-byte header.
  final int len;

  /// Payload length before truncation (`len - 8`).
  final int payloadLen;

  /// True when [payload] only holds the prefix of a truncated Data/EndData.
  final bool trunc;

  /// Payload bytes (without the 8-byte header); truncated when [trunc].
  final Uint8List payload;

  /// Decoded semantic fields plus any unknown future fields, kept verbatim.
  final Map<String, Object?> extra;

  bool get isClientToServer => dir == 'c2s';

  bool get isServerToClient => dir == 's2c';

  String? get typeName => extra['typeName'] as String?;

  int? get op => _intOrNull(extra['op']);

  String? get opName => extra['opName'] as String?;

  int? get response => _intOrNull(extra['response']);

  int? get event => _intOrNull(extra['event']);

  int? get tid => _intOrNull(extra['tid']);

  List<int>? get params {
    final value = extra['params'];
    if (value is List) {
      return value.whereType<int>().toList(growable: false);
    }
    return null;
  }

  /// Reconstructs the exact wire packet (8-byte header + payload).
  ///
  /// Throws [ReplayException] when this record is truncated: a truncated
  /// fixture cannot be byte-replayed; regenerate it with
  /// `--max-data-bytes 0`.
  Uint8List toWireBytes() {
    if (trunc) {
      throw ReplayException(
        'fixture packet #$seq (type $type, seq $seq) is truncated '
        '(${payload.length}/$payloadLen bytes); regenerate the fixture with '
        '--max-data-bytes 0 to replay it',
      );
    }
    return encodePtpIpFrame(type, payload);
  }

  static FixturePacket _parse(Map<String, Object?> rec, String context) {
    final seq = _requireInt(rec, 'seq', context);
    final t = _requireNumber(rec, 't', context).toDouble();
    final conn = _requireString(rec, 'conn', context);
    if (conn.isEmpty) {
      throw FixtureFormatException('$context: "conn" must not be empty');
    }
    final dir = _requireString(rec, 'dir', context);
    if (dir != 'c2s' && dir != 's2c') {
      throw FixtureFormatException(
        '$context: "dir" must be "c2s" or "s2c", got "$dir"',
      );
    }
    final type = _requireInt(rec, 'type', context);
    if (type < 1 || type > 14) {
      throw FixtureFormatException(
        '$context: "type" must be between 1 and 14, got $type',
      );
    }
    final len = _requireInt(rec, 'len', context);
    final payloadLen = _requireInt(rec, 'payloadLen', context);
    if (len < ptpIpHeaderLength) {
      throw FixtureFormatException(
        '$context: "len" must be at least $ptpIpHeaderLength, got $len',
      );
    }
    if (payloadLen != len - ptpIpHeaderLength) {
      throw FixtureFormatException(
        '$context: payloadLen $payloadLen does not match len $len - 8',
      );
    }

    var trunc = false;
    if (rec.containsKey('trunc')) {
      final value = rec['trunc'];
      if (value is! bool) {
        throw FixtureFormatException('$context: "trunc" must be a boolean');
      }
      trunc = value;
    }

    final hex = _requireString(rec, 'hex', context);
    final payload = _decodeHex(hex, context);
    if (trunc) {
      if (payload.length > payloadLen) {
        throw FixtureFormatException(
          '$context: truncated hex has ${payload.length} bytes, '
          'more than payloadLen $payloadLen',
        );
      }
    } else if (payload.length != payloadLen) {
      throw FixtureFormatException(
        '$context: hex has ${payload.length} bytes but payloadLen is '
        '$payloadLen (missing "trunc": true?)',
      );
    }

    final extra = <String, Object?>{};
    for (final entry in rec.entries) {
      if (!_corePacketKeys.contains(entry.key)) {
        extra[entry.key] = entry.value;
      }
    }

    return FixturePacket._(
      seq: seq,
      t: t,
      conn: conn,
      dir: dir,
      type: type,
      len: len,
      payloadLen: payloadLen,
      trunc: trunc,
      payload: payload,
      extra: extra,
    );
  }
}

/// A parsed JSONL fixture: header plus packets in capture order.
class Fixture {
  Fixture._(this.sourceName, this.header, this.packets);

  final String sourceName;
  final FixtureHeader header;
  final List<FixturePacket> packets;

  /// Parses fixture text (JSONL v1).
  static Fixture parse(String source, {String sourceName = '<memory>'}) {
    final lines = const LineSplitter().convert(source);
    final records = <Map<String, Object?>>[];
    final lineNumbers = <int>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) {
        continue;
      }
      final Object? decoded;
      try {
        decoded = jsonDecode(line);
      } on FormatException catch (e) {
        throw FixtureFormatException(
          '$sourceName:${i + 1}: invalid JSON: ${e.message}',
        );
      }
      records.add(_requireObject(decoded, '$sourceName:${i + 1}'));
      lineNumbers.add(i + 1);
    }
    if (records.isEmpty) {
      throw FixtureFormatException('$sourceName: empty fixture');
    }

    final headerContext = '$sourceName:${lineNumbers.first}';
    final headerRecord = records.first;
    if (headerRecord['kind'] != 'header') {
      throw FixtureFormatException(
        '$headerContext: first record must have "kind": "header"',
      );
    }
    final header = _parseHeader(headerRecord, headerContext);
    if (header.format != fixtureFormat) {
      throw FixtureFormatException(
        '$headerContext: unsupported format "${header.format}" '
        '(expected "$fixtureFormat")',
      );
    }
    if (header.version != fixtureVersion) {
      throw FixtureFormatException(
        '$headerContext: unsupported fixture version ${header.version} '
        '(supported: $fixtureVersion)',
      );
    }

    final packets = <FixturePacket>[];
    for (var i = 1; i < records.length; i++) {
      final context = '$sourceName:${lineNumbers[i]}';
      final record = records[i];
      if (record['kind'] != 'packet') {
        throw FixtureFormatException(
          '$context: expected "kind": "packet", got "${record['kind']}"',
        );
      }
      final packet = FixturePacket._parse(record, context);
      final expectedSeq = i;
      if (packet.seq != expectedSeq) {
        throw FixtureFormatException(
          '$context: expected seq $expectedSeq, got ${packet.seq}',
        );
      }
      if (packets.isNotEmpty && packet.t < packets.last.t) {
        throw FixtureFormatException(
          '$context: timestamps must be non-decreasing '
          '(packet #$expectedSeq t=${packet.t} < previous t=${packets.last.t})',
        );
      }
      packets.add(packet);
    }

    if (header.packets != packets.length) {
      throw FixtureFormatException(
        '$sourceName: header packets=${header.packets} but found '
        '${packets.length} packet records',
      );
    }

    return Fixture._(
      sourceName,
      header,
      List<FixturePacket>.unmodifiable(packets),
    );
  }

  /// Reads and parses a fixture file.
  static Fixture fromFile(File file) {
    return parse(file.readAsStringSync(), sourceName: file.path);
  }

  /// Packet with the given [seq], or throws [StateError].
  FixturePacket packetBySeq(int seq) {
    if (seq < 1 || seq > packets.length) {
      throw StateError('packet seq $seq out of range 1..${packets.length}');
    }
    return packets[seq - 1];
  }
}

const Set<String> _corePacketKeys = <String>{
  'kind',
  'seq',
  't',
  'conn',
  'dir',
  'type',
  'len',
  'payloadLen',
  'trunc',
  'hex',
};

FixtureHeader _parseHeader(Map<String, Object?> rec, String context) {
  final format = _requireString(rec, 'format', context);
  final version = _requireInt(rec, 'version', context);
  final name = _requireString(rec, 'name', context);
  final synthetic = rec['synthetic'];
  if (synthetic is! bool) {
    throw FixtureFormatException('$context: "synthetic" must be a boolean');
  }
  final packetCount = _requireInt(rec, 'packets', context);
  final channelsRaw = rec['channels'];
  if (channelsRaw is! Map) {
    throw FixtureFormatException('$context: "channels" must be an object');
  }
  final channels = <String, int>{};
  for (final entry in channelsRaw.entries) {
    final value = entry.value;
    if (value is! int) {
      throw FixtureFormatException(
        '$context: channels["${entry.key}"] must be an integer',
      );
    }
    channels[entry.key.toString()] = value;
  }
  final extra = <String, Object?>{};
  for (final entry in rec.entries) {
    if (!_coreHeaderKeys.contains(entry.key)) {
      extra[entry.key] = entry.value;
    }
  }
  return FixtureHeader(
    format: format,
    version: version,
    name: name,
    synthetic: synthetic,
    packets: packetCount,
    channels: Map<String, int>.unmodifiable(channels),
    extra: extra,
  );
}

const Set<String> _coreHeaderKeys = <String>{
  'kind',
  'format',
  'version',
  'name',
  'synthetic',
  'packets',
  'channels',
};

Map<String, Object?> _requireObject(Object? value, String context) {
  if (value is Map<String, Object?>) {
    return value;
  }
  if (value is Map) {
    return value.map(
      (key, item) => MapEntry(key.toString(), item as Object?),
    );
  }
  throw FixtureFormatException('$context: expected a JSON object');
}

String _requireString(Map<String, Object?> rec, String key, String context) {
  final value = rec[key];
  if (value is! String) {
    throw FixtureFormatException('$context: "$key" must be a string');
  }
  return value;
}

int _requireInt(Map<String, Object?> rec, String key, String context) {
  final value = rec[key];
  if (value is! int) {
    throw FixtureFormatException('$context: "$key" must be an integer');
  }
  return value;
}

num _requireNumber(Map<String, Object?> rec, String key, String context) {
  final value = rec[key];
  if (value is! num) {
    throw FixtureFormatException('$context: "$key" must be a number');
  }
  return value;
}

int? _intOrNull(Object? value) => value is int ? value : null;

Uint8List _decodeHex(String hex, String context) {
  if (hex.length.isOdd) {
    throw FixtureFormatException('$context: "hex" has odd length');
  }
  final out = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    final high = _hexNibble(hex.codeUnitAt(i * 2));
    final low = _hexNibble(hex.codeUnitAt(i * 2 + 1));
    if (high < 0 || low < 0) {
      throw FixtureFormatException('$context: "hex" contains non-hex digits');
    }
    out[i] = (high << 4) | low;
  }
  return out;
}

int _hexNibble(int codeUnit) {
  if (codeUnit >= 0x30 && codeUnit <= 0x39) return codeUnit - 0x30;
  if (codeUnit >= 0x61 && codeUnit <= 0x66) return codeUnit - 0x61 + 10;
  if (codeUnit >= 0x41 && codeUnit <= 0x46) return codeUnit - 0x41 + 10;
  return -1;
}
