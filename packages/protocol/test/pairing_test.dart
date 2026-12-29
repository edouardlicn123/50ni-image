import 'dart:typed_data';

import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

import 'support/fake_camera.dart';

Uint8List _guidWithFirstByte(int first, [int fill = 0]) {
  final bytes = Uint8List(guidLength)..fillRange(0, guidLength, fill);
  bytes[0] = first;
  return bytes;
}

GuidGenerator _sequenceGenerator(int start) {
  var next = start;
  return () => _guidWithFirstByte(next++);
}

void main() {
  group('guid helpers', () {
    test('parseGuidHex accepts common hex forms and rejects invalid input', () {
      final bytes = parseGuidHex('000102030405060708090A0B0C0D0E0F');
      expect(bytes, isNotNull);
      expect(bytes, hasLength(16));
      expect(bytes!.first, 0x00);
      expect(bytes.last, 0x0F);

      expect(parseGuidHex('00010203-0405-0607-0809-0a0b0c0d0e0f'), bytes);
      expect(parseGuidHex('{00010203-0405-0607-0809-0a0b0c0d0e0f}'), bytes);
      expect(parseGuidHex('0x000102030405060708090a0b0c0d0e0f'), bytes);

      expect(parseGuidHex(null), isNull);
      expect(parseGuidHex(''), isNull);
      expect(parseGuidHex('001122'), isNull);
      expect(parseGuidHex('zz0102030405060708090a0b0c0d0e0f'), isNull);
    });

    test('maskGuidHex never exposes the full GUID', () {
      const hex = '000102030405060708090a0b0c0d0e0f';
      final masked = maskGuidHex(hex);
      expect(masked, '0001…0e0f');
      expect(hex.contains(masked), isFalse);
      expect(maskGuidHex('abcd'), '…');

      final raw = Uint8List.fromList(List<int>.generate(16, (i) => i));
      expect(maskGuid(raw), '0001…0e0f');
    });

    test('MemoryGuidStore round-trips copies and rejects wrong sizes',
        () async {
      final store = MemoryGuidStore();
      expect(await store.read(), isNull);

      final guid = _guidWithFirstByte(0x42, 0x99);
      await store.write(guid);
      guid[1] = 0x00; // mutate caller buffer; store must keep its own copy
      final read = await store.read();
      expect(read, isNotNull);
      expect(read![1], 0x99);

      await expectLater(
        store.write(Uint8List(4)),
        throwsArgumentError,
      );
      await store.delete();
      expect(await store.read(), isNull);
    });
  });

  group('PairingIdentity', () {
    test('creates and persists a GUID once, then reuses it across instances',
        () async {
      final store = MemoryGuidStore();
      final first = PairingIdentity(store, generator: _sequenceGenerator(1));
      final created = await first.resolve();
      expect(created.created, isTrue);
      expect(created.guid, _guidWithFirstByte(1));

      final again = await first.resolve();
      expect(again.created, isFalse);
      expect(again.guid, created.guid);

      // Simulates an app restart over the same persistent store.
      final restarted =
          PairingIdentity(store, generator: _sequenceGenerator(9));
      final reused = await restarted.resolve();
      expect(reused.created, isFalse);
      expect(reused.guid, created.guid);
    });

    test('replaces a corrupt stored GUID and overwrites storage', () async {
      final store = MemoryGuidStore(Uint8List.fromList(<int>[1, 2, 3]));
      final identity = PairingIdentity(store, generator: _sequenceGenerator(7));
      final resolved = await identity.resolve();
      expect(resolved.created, isTrue);
      expect(resolved.guid, _guidWithFirstByte(7));
      expect(await store.read(), resolved.guid);
    });

    test('reset rotates the GUID and persists it; clear forgets it', () async {
      final store = MemoryGuidStore();
      final identity = PairingIdentity(store, generator: _sequenceGenerator(3));
      final initial = await identity.resolve();
      final rotated = await identity.reset();
      expect(rotated, isNot(initial.guid));
      expect(rotated, _guidWithFirstByte(4));
      expect(await store.read(), rotated);

      await identity.clear();
      expect(await store.read(), isNull);
      final fresh = await identity.resolve();
      expect(fresh.created, isTrue);
      expect(fresh.guid, _guidWithFirstByte(5));
    });

    test('rejects a generator that does not return 16 bytes', () async {
      final identity = PairingIdentity(
        MemoryGuidStore(),
        generator: () => Uint8List(4),
      );
      await expectLater(identity.resolve(), throwsStateError);
    });
  });

  group('PairingGuidance', () {
    test('maps InitFail reasons to distinct user instructions', () {
      final rejected = PairingGuidance.forInitFail(0);
      expect(rejected.title, contains('配对'));
      expect(rejected.steps, isNotEmpty);
      expect(rejected.toLogLines().first, contains(rejected.title));

      final busy = PairingGuidance.forInitFail(1);
      expect(busy.title, contains('相机忙'));

      final unknown = PairingGuidance.forInitFail(9);
      expect(unknown.reason, 9);
      expect(unknown.steps, isNotEmpty);
    });

    test('parses X_PTP_PairingNecessity values', () {
      expect(parsePairingNecessity('Necessary'), PairingNecessity.necessary);
      expect(
        parsePairingNecessity(' unnecessary '),
        PairingNecessity.unnecessary,
      );
      expect(parsePairingNecessity(''), PairingNecessity.unknown);
      expect(parsePairingNecessity(null), PairingNecessity.unknown);
    });
  });

  group('Pairing connect flow', () {
    test('persists the GUID before connecting and reuses it on reconnect',
        () async {
      final store = MemoryGuidStore();
      final camera = FakeCamera();
      Pairing makePairing() => Pairing(
            store: store,
            openCommand: () => camera.newCommandTransport(),
            openEvent: () => camera.newEventTransport(),
            generator: _sequenceGenerator(0x10),
            timeout: const Duration(seconds: 1),
          );

      final first = await makePairing().connect();
      expect(first.guidCreated, isTrue);
      expect(first.guid, _guidWithFirstByte(0x10));
      expect(await store.read(), first.guid);
      expect(camera.initGuids, hasLength(1));
      expect(camera.initGuids.single, first.guid);
      await first.close();

      // New Pairing over the same store (app restart) keeps the same GUID.
      final second = await makePairing().connect();
      expect(second.guidCreated, isFalse);
      expect(second.guid, first.guid);
      expect(camera.initGuids, hasLength(2));
      expect(camera.initGuids[1], first.guid);
      await second.close();
      expect(await store.read(), first.guid);
    });

    test('resetGuid rotates the persisted identity', () async {
      final store = MemoryGuidStore();
      final camera = FakeCamera();
      final pairing = Pairing(
        store: store,
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        generator: _sequenceGenerator(0x20),
        timeout: const Duration(seconds: 1),
      );
      final first = await pairing.connect();
      await first.close();
      final rotated = await pairing.resetGuid();
      expect(rotated, _guidWithFirstByte(0x21));
      expect(await store.read(), rotated);

      final second = await pairing.connect();
      expect(second.guid, rotated);
      expect(second.guidCreated, isFalse);
      expect(camera.initGuids[1], rotated);
      await second.close();
    });

    test(
        'InitFail rejected keeps the stored GUID and throws guidance; '
        'retrying after camera accepts succeeds with the same GUID', () async {
      final store = MemoryGuidStore();
      final accepting = <String>{};
      final camera = FakeCamera(acceptedGuids: accepting);
      final logs = <String>[];
      final pairing = Pairing(
        store: store,
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        generator: _sequenceGenerator(0x30),
        timeout: const Duration(seconds: 1),
        onLog: logs.add,
      );

      await expectLater(
        pairing.connect(),
        throwsA(
          isA<PairingRequiredException>()
              .having((e) => e.reason, 'reason', 0)
              .having((e) => e.reasonName, 'reasonName', 'RejectedInitiator')
              .having((e) => e.guid, 'guid', _guidWithFirstByte(0x30))
              .having((e) => e.guidance.title, 'guidance', contains('配对')),
        ),
      );
      expect(await store.read(), _guidWithFirstByte(0x30));
      expect(camera.eventTransportsOpened, 0);
      expect(camera.initRequests, 1);
      expect(pairing.lastGuidance, isNotNull);
      expect(logs.join('\n'), contains('配对引导：相机要求配对确认'));
      expect(logs.join('\n'), contains('本机 GUID 3000…0000 保持不变'));

      // User confirms on the camera: the same GUID is now accepted.
      accepting.add(guidToHex(_guidWithFirstByte(0x30)));
      final conn = await pairing.connect();
      expect(conn.info.cameraName, 'ILCE-7C');
      expect(conn.guid, _guidWithFirstByte(0x30));
      expect(conn.guidCreated, isFalse);
      expect(camera.initRequests, 2);
      expect(camera.initGuids[1], camera.initGuids[0]);
      expect(pairing.lastGuidance, isNull);
      await conn.close();
    });

    test('busy rejection is retried with the same GUID and can succeed',
        () async {
      final store = MemoryGuidStore();
      final camera = FakeCamera(busyRejections: 1);
      final logs = <String>[];
      final pairing = Pairing(
        store: store,
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        generator: _sequenceGenerator(0x40),
        timeout: const Duration(seconds: 1),
        busyRetries: 2,
        retryDelay: Duration.zero,
        onLog: logs.add,
      );

      final conn = await pairing.connect();
      expect(conn.info.cameraName, 'ILCE-7C');
      expect(camera.initRequests, 2);
      expect(camera.initGuids, everyElement(_guidWithFirstByte(0x40)));
      expect(logs.join('\n'), contains('沿用同一 GUID 重试'));
      await conn.close();
    });

    test('persistent busy rejection throws guidance after bounded retries',
        () async {
      final store = MemoryGuidStore();
      final camera = FakeCamera(busyRejections: 10);
      final pairing = Pairing(
        store: store,
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        generator: _sequenceGenerator(0x50),
        timeout: const Duration(seconds: 1),
        busyRetries: 2,
        retryDelay: Duration.zero,
      );

      await expectLater(
        pairing.connect(),
        throwsA(
          isA<PairingRequiredException>()
              .having((e) => e.reason, 'reason', 1)
              .having((e) => e.guidance.title, 'title', contains('相机忙')),
        ),
      );
      expect(camera.initRequests, 3);
      expect(await store.read(), _guidWithFirstByte(0x50));
    });
  });

  group('HandshakeProbe with persistent GUID', () {
    test('logs a masked GUID, persists it, and reuses it on the next run',
        () async {
      final store = MemoryGuidStore();
      final camera = FakeCamera();
      Future<ProbeReport> runProbe() => HandshakeProbe(
            openCommand: () => camera.newCommandTransport(),
            openEvent: () => camera.newEventTransport(),
            guidStore: store,
            generator: () => Uint8List.fromList(
              List<int>.generate(16, (i) => i + 1),
            ),
            timeout: const Duration(seconds: 1),
          ).run();

      final first = await runProbe();
      expect(first.ok, isTrue, reason: first.logs.join('\n'));
      expect(first.guidCreated, isTrue);
      expect(first.initiatorGuidMasked, '0102…0f10');
      final fullLog = first.logs.join('\n');
      expect(fullLog, contains('本机 GUID 0102…0f10（首次生成并已保存）'));
      expect(fullLog, contains('InitCommandRequest guid=0102…0f10'));
      // The full GUID must never appear in logs.
      expect(fullLog, isNot(contains('0102030405060708090a0b0c0d0e0f1011')));
      expect(camera.initGuids.single, hasLength(16));

      final second = await runProbe();
      expect(second.ok, isTrue, reason: second.logs.join('\n'));
      expect(second.guidCreated, isFalse);
      expect(second.initiatorGuidMasked, '0102…0f10');
      expect(second.logs.join('\n'), contains('已保存，复用'));
      expect(camera.initGuids[1], camera.initGuids[0]);
      expect(await store.read(), camera.initGuids[0]);
    });

    test('InitFail surfaces pairing guidance steps in the report', () async {
      final camera = FakeCamera(rejectInitReason: 0);
      final report = await HandshakeProbe(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        guidStore: MemoryGuidStore(),
        timeout: const Duration(seconds: 1),
      ).run();

      expect(report.ok, isFalse);
      expect(report.stage, 'InitFail');
      expect(report.guidance, isNotNull);
      expect(report.pairingSteps, isNotEmpty);
      expect(report.logs.join('\n'), contains('相机要求配对确认'));
      expect(report.initiatorGuidMasked, isNotNull);
    });
  });
}
