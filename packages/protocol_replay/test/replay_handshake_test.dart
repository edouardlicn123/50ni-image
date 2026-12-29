import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:protocol/protocol.dart';
import 'package:protocol_replay/protocol_replay.dart';
import 'package:test/test.dart';

const String _fixturePath = 'test/fixtures/synthetic_handshake.jsonl';

void main() {
  test('replays a full handshake from synthetic_handshake.jsonl', () async {
    final fixture = Fixture.fromFile(File(_fixturePath));
    expect(fixture.header.name, 'synthetic_handshake');
    expect(fixture.packets, hasLength(33));

    final camera = ReplayCamera(fixture);
    final cmd = _ChannelClient(camera.open('cmd'));
    await cmd.connect();
    final event = _ChannelClient(camera.open('event'));
    await event.connect();
    try {
      // --- Handshake: InitCommandRequest -> InitCommandAck ---
      await _send(cmd, fixture, 1);
      final initAck = await _expectPacket(cmd, fixture, 2);
      expect(_readU32(initAck.payload, 0), 1, reason: 'connectionNumber');

      // --- Event channel: InitEventRequest -> InitEventAck ---
      await _send(event, fixture, 3);
      final eventAck = await _expectPacket(event, fixture, 4);
      expect(eventAck.payload, isEmpty);

      // --- Probe on the event channel ---
      await _send(event, fixture, 5);
      final probeResponse = await _expectPacket(event, fixture, 6);
      expect(probeResponse.payload, isEmpty);

      // --- SDIO initialization: OpenSession, Connect[1], Connect[2] ---
      await _sendAndExpect(cmd, fixture, 7, 8);
      await _sendAndExpect(cmd, fixture, 9, 10);
      await _sendAndExpect(cmd, fixture, 11, 12);

      // --- SDIO_GetExtDeviceInfo [300]: StartData + Data + EndData + OK ---
      await _send(cmd, fixture, 13);
      final extStart = await _expectPacket(cmd, fixture, 14);
      final extData1 = await _expectPacket(cmd, fixture, 15);
      final extData2 = await _expectPacket(cmd, fixture, 16);
      final extResponse = await _expectPacket(cmd, fixture, 17);
      expect(_readU64(extStart.payload, 4), 16);
      final extData = <int>[
        ...extData1.payload.sublist(4),
        ...extData2.payload.sublist(4),
      ];
      expect(extData, hasLength(16));
      expect(_readU16(extResponse.payload, 0), 0x2001, reason: 'OK');
      expect(_readU32(extResponse.payload, 2), 4, reason: 'tid');

      // --- SDIO_Connect[3] ---
      await _sendAndExpect(cmd, fixture, 18, 19);

      // --- GetDeviceInfo: 137 bytes split across Data + EndData ---
      await _send(cmd, fixture, 20);
      final infoStart = await _expectPacket(cmd, fixture, 21);
      final infoData = await _expectPacket(cmd, fixture, 22);
      final infoEnd = await _expectPacket(cmd, fixture, 23);
      final infoResponse = await _expectPacket(cmd, fixture, 24);
      expect(_readU64(infoStart.payload, 4), 137);
      expect(_readU32(infoData.payload, 0), 6, reason: 'Data tid');
      expect(_readU32(infoEnd.payload, 0), 6, reason: 'EndData tid');
      final deviceInfo = <int>[
        ...infoData.payload.sublist(4),
        ...infoEnd.payload.sublist(4),
      ];
      expect(deviceInfo, hasLength(137));
      expect(_containsUtf16Le(deviceInfo, 'ILCE-7C'), isTrue);
      expect(_containsUtf16Le(deviceInfo, '2.02'), isTrue);
      expect(_readU16(infoResponse.payload, 0), 0x2001);

      // --- GetStorageIDs (no Data packet, only EndData) ---
      await _send(cmd, fixture, 25);
      final storageStart = await _expectPacket(cmd, fixture, 26);
      final storageEnd = await _expectPacket(cmd, fixture, 27);
      final storageResponse = await _expectPacket(cmd, fixture, 28);
      expect(_readU64(storageStart.payload, 4), 12);
      expect(storageEnd.payload, hasLength(16));
      expect(_readU16(storageResponse.payload, 0), 0x2001);

      // --- Camera pushed SDIE_ObjectPropChanged after GetStorageIDs ---
      // It was delivered to the event channel while flushing the cmd
      // response burst, before the next cmd request (#30).
      final eventFrame = await _expectPacket(event, fixture, 29);
      expect(_readU16(eventFrame.payload, 0), 0xC203);
      expect(_readU32(eventFrame.payload, 2), 0, reason: 'event tid');
      expect(_readU32(eventFrame.payload, 6), 1, reason: 'event param');

      // --- Final refresh: SDIO_GetAllExtDevicePropInfo [1] ---
      await _send(cmd, fixture, 30);
      final propsStart = await _expectPacket(cmd, fixture, 31);
      final propsEnd = await _expectPacket(cmd, fixture, 32);
      final propsResponse = await _expectPacket(cmd, fixture, 33);
      expect(_readU64(propsStart.payload, 4), 30);
      expect(propsEnd.payload, hasLength(34));
      final propsData = propsEnd.payload.sublist(4);
      expect(_readU32(propsData, 0), 2, reason: 'property count header');
      expect(_readU32(propsData, 4), 0, reason: 'property reserved header');
      expect(propsData.sublist(8, 10), <int>[0x21, 0xd2], reason: '0xD221');
      expect(_readU16(propsResponse.payload, 0), 0x2001);

      expect(camera.cursor, fixture.packets.length);
      expect(camera.isExhausted, isTrue);
    } finally {
      await cmd.close();
      await event.close();
      await camera.dispose();
    }
  });

  test('reassembles a frame split across multiple sends', () async {
    final fixture = Fixture.fromFile(File(_fixturePath));
    final camera = ReplayCamera(fixture);
    final cmd = _ChannelClient(camera.open('cmd'));
    await cmd.connect();
    try {
      final bytes = fixture.packetBySeq(1).toWireBytes();
      await cmd.sendRaw(bytes.sublist(0, 5));
      await cmd.sendRaw(bytes.sublist(5));
      await _expectPacket(cmd, fixture, 2);
    } finally {
      await cmd.close();
      await camera.dispose();
    }
  });

  test('rejects an out-of-order client packet', () async {
    final fixture = Fixture.fromFile(File(_fixturePath));
    final camera = ReplayCamera(fixture);
    final cmd = _ChannelClient(camera.open('cmd'));
    await cmd.connect();
    try {
      // Packet #7 (SDIO_OpenSession) arrives while #1 (InitCommandRequest)
      // is expected.
      await expectLater(
        cmd.sendRaw(fixture.packetBySeq(7).toWireBytes()),
        throwsA(
          isA<ReplayMismatchException>().having(
            (e) => e.message,
            'message',
            allOf(contains('#1'), contains('InitCommandRequest')),
          ),
        ),
      );
    } finally {
      await cmd.close();
      await camera.dispose();
    }
  });

  test('rejects a wrong opCode with a semantic mismatch', () async {
    final fixture = Fixture.parse(
      <String>[
        _headerJson(packets: 2),
        _packetJson(
          seq: 1,
          dir: 'c2s',
          type: 6,
          payload: _hexBytes('010000001092010000000100000000000000'),
        ),
        _packetJson(
          seq: 2,
          dir: 's2c',
          type: 7,
          payload: _hexBytes('012001000000'),
        ),
      ].join('\n'),
    );
    final camera = ReplayCamera(fixture);
    final cmd = _ChannelClient(camera.open('cmd'));
    await cmd.connect();
    try {
      // Same phase/tid/params, but opCode SDIO_Connect (0x9201) instead of
      // SDIO_OpenSession (0x9210).
      final wrongOp = _encodeFrame(
        6,
        _hexBytes('010000000192010000000100000000000000'),
      );
      await expectLater(
        cmd.sendRaw(wrongOp),
        throwsA(
          isA<ReplayMismatchException>().having(
            (e) => e.message,
            'message',
            allOf(contains('opCode'), contains('0x9210'), contains('0x9201')),
          ),
        ),
      );
    } finally {
      await cmd.close();
      await camera.dispose();
    }
  });

  test('fails clearly when the script would emit a truncated packet', () async {
    final fixture = Fixture.parse(
      <String>[
        _headerJson(packets: 2),
        _packetJson(
          seq: 1,
          dir: 'c2s',
          type: 13,
          payload: Uint8List(0),
        ),
        _packetJson(
          seq: 2,
          dir: 's2c',
          type: 10,
          payload: Uint8List.fromList([0, 0, 0, 0, 0x11, 0x22]),
          payloadLen: 12,
          trunc: true,
        ),
      ].join('\n'),
    );
    final camera = ReplayCamera(fixture);
    final cmd = _ChannelClient(camera.open('cmd'));
    await cmd.connect();
    try {
      await expectLater(
        cmd.sendRaw(_encodeFrame(13, Uint8List(0))),
        throwsA(
          isA<ReplayException>().having(
            (e) => e.message,
            'message',
            contains('--max-data-bytes 0'),
          ),
        ),
      );
    } finally {
      await cmd.close();
      await camera.dispose();
    }
  });
}

Future<void> _send(_ChannelClient client, Fixture fixture, int seq) async {
  final packet = fixture.packetBySeq(seq);
  expect(packet.dir, 'c2s');
  await client.sendRaw(packet.toWireBytes());
}

Future<void> _sendAndExpect(
  _ChannelClient client,
  Fixture fixture,
  int requestSeq,
  int responseSeq,
) async {
  await _send(client, fixture, requestSeq);
  await _expectPacket(client, fixture, responseSeq);
}

Future<WireFrame> _expectPacket(
  _ChannelClient client,
  Fixture fixture,
  int seq,
) async {
  final packet = fixture.packetBySeq(seq);
  expect(packet.dir, 's2c');
  final frame = await client.nextFrame();
  expect(frame.type, packet.type, reason: 'packet #$seq type');
  expect(
    frame.payload,
    orderedEquals(packet.payload),
    reason: 'packet #$seq payload',
  );
  return frame;
}

class WireFrame {
  const WireFrame(this.type, this.payload);

  final int type;
  final Uint8List payload;
}

class _ChannelClient {
  _ChannelClient(this.transport) {
    _subscription = transport.incoming.listen(_onChunk, onDone: _onDone);
  }

  final Transport transport;
  late final StreamSubscription<Uint8List> _subscription;
  final List<int> _buffer = <int>[];
  final Queue<WireFrame> _ready = Queue<WireFrame>();
  final Queue<Completer<WireFrame>> _waiters = Queue<Completer<WireFrame>>();
  bool _done = false;

  Future<void> connect() => transport.connect();

  Future<void> sendRaw(Uint8List bytes) => transport.send(bytes);

  Future<WireFrame> nextFrame() {
    if (_ready.isNotEmpty) {
      return Future<WireFrame>.value(_ready.removeFirst());
    }
    if (_done) {
      return Future<WireFrame>.error(
        StateError('incoming stream closed before the expected frame'),
      );
    }
    final completer = Completer<WireFrame>();
    _waiters.add(completer);
    return completer.future;
  }

  Future<void> close() async {
    await _subscription.cancel();
    await transport.close();
  }

  void _onChunk(Uint8List chunk) {
    _buffer.addAll(chunk);
    var offset = 0;
    while (_buffer.length - offset >= 8) {
      final length = _readU32FromList(_buffer, offset);
      final type = _readU32FromList(_buffer, offset + 4);
      if (length < 8) {
        _failAll(StateError('invalid frame length $length'));
        return;
      }
      if (_buffer.length - offset < length) {
        break;
      }
      final payload = Uint8List.fromList(
        _buffer.sublist(offset + 8, offset + length),
      );
      offset += length;
      final frame = WireFrame(type, payload);
      if (_waiters.isNotEmpty) {
        _waiters.removeFirst().complete(frame);
      } else {
        _ready.add(frame);
      }
    }
    if (offset > 0) {
      _buffer.removeRange(0, offset);
    }
  }

  void _onDone() {
    _done = true;
    _failAll(
      StateError('incoming stream closed before the expected frame'),
    );
  }

  void _failAll(Object error) {
    while (_waiters.isNotEmpty) {
      _waiters.removeFirst().completeError(error);
    }
  }
}

Uint8List _encodeFrame(int type, Uint8List payload) {
  final out = Uint8List(8 + payload.length);
  final header = ByteData.sublistView(out, 0, 8);
  header.setUint32(0, out.length, Endian.little);
  header.setUint32(4, type, Endian.little);
  out.setRange(8, out.length, payload);
  return out;
}

int _readU16(List<int> bytes, int offset) =>
    bytes[offset] | (bytes[offset + 1] << 8);

int _readU32(List<int> bytes, int offset) =>
    bytes[offset] |
    (bytes[offset + 1] << 8) |
    (bytes[offset + 2] << 16) |
    (bytes[offset + 3] << 24);

int _readU32FromList(List<int> bytes, int offset) => _readU32(bytes, offset);

int _readU64(List<int> bytes, int offset) {
  final low = _readU32(bytes, offset);
  final high = _readU32(bytes, offset + 4);
  return low + (high << 32);
}

bool _containsUtf16Le(List<int> haystack, String needle) {
  final pattern = <int>[];
  for (final unit in needle.codeUnits) {
    pattern
      ..add(unit & 0xFF)
      ..add(unit >> 8);
  }
  for (var i = 0; i + pattern.length <= haystack.length; i++) {
    var match = true;
    for (var j = 0; j < pattern.length; j++) {
      if (haystack[i + j] != pattern[j]) {
        match = false;
        break;
      }
    }
    if (match) {
      return true;
    }
  }
  return false;
}

String _headerJson({required int packets}) => jsonEncode({
      'kind': 'header',
      'format': fixtureFormat,
      'version': fixtureVersion,
      'name': 'inline',
      'synthetic': true,
      'packets': packets,
      'channels': {'cmd': packets},
    });

String _packetJson({
  required int seq,
  required String dir,
  required int type,
  required List<int> payload,
  int? payloadLen,
  bool trunc = false,
}) {
  final declaredPayloadLen = payloadLen ?? payload.length;
  return jsonEncode({
    'kind': 'packet',
    'seq': seq,
    't': seq / 100,
    'conn': 'cmd',
    'dir': dir,
    'type': type,
    'len': 8 + declaredPayloadLen,
    'payloadLen': declaredPayloadLen,
    if (trunc) 'trunc': true,
    'hex': payload.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
  });
}

Uint8List _hexBytes(String hex) {
  final out = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}
