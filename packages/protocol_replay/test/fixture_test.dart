import 'dart:convert';
import 'dart:io';

import 'package:protocol_replay/protocol_replay.dart';
import 'package:test/test.dart';

const String _fixturePath = 'test/fixtures/synthetic_handshake.jsonl';

void main() {
  group('Fixture', () {
    test('parses synthetic_handshake.jsonl (header + 33 packets)', () {
      final fixture = Fixture.fromFile(File(_fixturePath));
      expect(fixture.header.format, fixtureFormat);
      expect(fixture.header.version, fixtureVersion);
      expect(fixture.header.name, 'synthetic_handshake');
      expect(fixture.header.synthetic, isTrue);
      expect(fixture.header.packets, 33);
      expect(fixture.header.channels, {'cmd': 28, 'event': 5});
      expect(fixture.packets, hasLength(33));

      for (var i = 0; i < fixture.packets.length; i++) {
        expect(fixture.packets[i].seq, i + 1);
      }

      final openSession = fixture.packetBySeq(7);
      expect(openSession.conn, 'cmd');
      expect(openSession.dir, 'c2s');
      expect(openSession.type, 6);
      expect(openSession.op, 0x9210);
      expect(openSession.opName, 'SDIO_OpenSession');
      expect(openSession.tid, 1);
      expect(openSession.params, [1, 0]);
      expect(openSession.payloadLen, 18);

      // Wire bytes = 8-byte LE header (length + type) + payload.
      final wire = fixture.packetBySeq(1).toWireBytes();
      expect(wire, hasLength(52));
      expect(wire.sublist(0, 4), [52, 0, 0, 0]);
      expect(wire.sublist(4, 8), [1, 0, 0, 0]);
      expect(wire.sublist(8), fixture.packetBySeq(1).payload);
    });

    test('ignores unknown fields and tolerates truncated Data records', () {
      final source = <String>[
        jsonEncode({
          'kind': 'header',
          'format': fixtureFormat,
          'version': fixtureVersion,
          'name': 'truncated_demo',
          'synthetic': true,
          'packets': 2,
          'channels': {'cmd': 2},
          'futureHeaderField': 'ok',
        }),
        jsonEncode({
          'kind': 'packet',
          'seq': 1,
          't': 0,
          'conn': 'cmd',
          'dir': 'c2s',
          'type': 6,
          'len': 18,
          'payloadLen': 10,
          'hex': '01000000011006000000',
          'futureField': [1, 2, 3],
        }),
        jsonEncode({
          'kind': 'packet',
          'seq': 2,
          't': 0.1,
          'conn': 'cmd',
          'dir': 's2c',
          'type': 10,
          'len': 20,
          'payloadLen': 12,
          'trunc': true,
          'dataLen': 8,
          'hex': '060000001122',
        }),
      ].join('\n');

      final fixture = Fixture.parse(source, sourceName: 'inline');
      expect(fixture.header.extra['futureHeaderField'], 'ok');
      expect(fixture.packets[0].extra['futureField'], [1, 2, 3]);
      expect(fixture.packets[1].trunc, isTrue);
      expect(fixture.packets[1].payload, [6, 0, 0, 0, 0x11, 0x22]);
      expect(
        fixture.packets[1].toWireBytes,
        throwsA(isA<ReplayException>()),
      );
    });

    test('rejects malformed fixtures with FixtureFormatException', () {
      Map<String, Object?> header({
        String format = fixtureFormat,
        int version = fixtureVersion,
        int packets = 1,
      }) =>
          {
            'kind': 'header',
            'format': format,
            'version': version,
            'name': 'demo',
            'synthetic': true,
            'packets': packets,
            'channels': {'cmd': 1},
          };
      Map<String, Object?> packet({
        int seq = 1,
        int len = 16,
        int payloadLen = 8,
        String hex = '0100000001100600',
        String dir = 'c2s',
      }) =>
          {
            'kind': 'packet',
            'seq': seq,
            't': 0,
            'conn': 'cmd',
            'dir': dir,
            'type': 6,
            'len': len,
            'payloadLen': payloadLen,
            'hex': hex,
          };
      String join(List<Map<String, Object?>> records) =>
          records.map(jsonEncode).join('\n');

      expect(
        () => Fixture.parse(join([header(format: 'other-format'), packet()])),
        throwsA(isA<FixtureFormatException>()),
      );
      expect(
        () => Fixture.parse(join([header(version: 2), packet()])),
        throwsA(isA<FixtureFormatException>()),
      );
      expect(
        () => Fixture.parse(join([header(packets: 2), packet()])),
        throwsA(isA<FixtureFormatException>()),
      );
      expect(
        () => Fixture.parse(join([header(), packet(seq: 2)])),
        throwsA(isA<FixtureFormatException>()),
      );
      expect(
        () => Fixture.parse(
          join([header(), packet(len: 16, payloadLen: 7)]),
        ),
        throwsA(isA<FixtureFormatException>()),
      );
      expect(
        () => Fixture.parse(join([header(), packet(hex: 'zz')])),
        throwsA(isA<FixtureFormatException>()),
      );
      expect(
        () => Fixture.parse('not json'),
        throwsA(isA<FixtureFormatException>()),
      );
      expect(
        () => Fixture.parse(''),
        throwsA(isA<FixtureFormatException>()),
      );
    });
  });
}
