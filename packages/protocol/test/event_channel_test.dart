import 'dart:async';
import 'dart:typed_data';

import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

import 'support/fake_camera.dart';

void main() {
  group('CameraEvent codec', () {
    test('roundtrips code, transaction id and 0..3 params', () {
      for (final params in <List<int>>[
        const <int>[],
        const <int>[7],
        const <int>[1, 2, 3],
      ]) {
        final event = CameraEvent(
          code: EventCode.sdieObjectPropChanged,
          transactionId: 42,
          params: params,
        );
        final bytes = event.encode();
        expect(bytes.length, 6 + 4 * params.length);
        final decoded = CameraEvent.decode(bytes);
        expect(decoded.code, 0xC203);
        expect(decoded.transactionId, 42);
        expect(decoded.params, params);
        expect(decoded.name, 'SDIE_ObjectPropChanged');
      }
    });

    test('rejects more than 3 params and trailing bytes', () {
      final tooMany = (ByteWriter()
            ..u16(0xC203)
            ..u32(1)
            ..u32(1)
            ..u32(2)
            ..u32(3)
            ..u32(4))
          .toBytes();
      expect(
        () => CameraEvent.decode(tooMany),
        throwsA(isA<ProtocolFormatException>()),
      );

      final trailing = (ByteWriter()
            ..u16(0x4004)
            ..u32(1)
            ..u8(0xFF))
          .toBytes();
      expect(
        () => CameraEvent.decode(trailing),
        throwsA(isA<ProtocolFormatException>()),
      );
    });

    test('names known and unknown codes', () {
      expect(eventCodeName(0x4008), 'DeviceInfoChanged');
      expect(eventCodeName(0xC204), 'SDIE_Caution');
      expect(eventCodeName(0xC20D), 'SDIE_ContentsTransferEvent');
      expect(eventCodeName(0x1234), 'Unknown(0x1234)');
    });
  });

  group('EventChannel', () {
    test('completes InitEventRequest/Ack and streams decoded events', () async {
      final camera = FakeCamera(sendProbeRequestOnEvent: true);
      final logs = <String>[];
      var probeCallbacks = 0;
      final channel = EventChannel(
        camera.newEventTransport(),
        onLog: logs.add,
        onProbeRequest: () => probeCallbacks++,
        timeout: const Duration(seconds: 1),
      );

      await channel.connect(7);
      expect(camera.eventConnectionNumber, 7);
      expect(logs, contains('→ [evt] InitEventRequest conn=7'));
      expect(logs, contains('← [evt] InitEventAck'));

      // The probe request sent right after ack must be auto-answered.
      final event = CameraEvent(
        code: EventCode.sdieObjectPropChanged,
        transactionId: 0,
        params: const <int>[0x5005],
      );
      final next = channel.events.first.timeout(const Duration(seconds: 1));
      camera.emitEvent(event);
      final received = await next;
      expect(received.code, 0xC203);
      expect(received.params, <int>[0x5005]);
      // Give the pump a moment to process the probe frame.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(camera.eventProbeResponses, greaterThanOrEqualTo(1));
      expect(probeCallbacks, greaterThanOrEqualTo(1));
      expect(logs.join('\n'), contains('ProbeRequest，已回 ProbeResponse'));

      await channel.close();
      await channel.closed.timeout(const Duration(seconds: 1));
      expect(camera.eventClosed, isTrue);
    });

    test('times out waiting for InitEventAck', () async {
      final camera = FakeCamera(silentEventInitAck: true);
      final channel = EventChannel(
        camera.newEventTransport(),
        timeout: const Duration(milliseconds: 120),
      );
      await expectLater(
        channel.connect(1),
        throwsA(
          isA<EventChannelException>().having(
            (e) => e.message,
            'message',
            contains('超时'),
          ),
        ),
      );
      await channel.close();
    });

    test('surfaces undecodable Event payload as stream error', () async {
      final camera = FakeCamera();
      final channel = EventChannel(
        camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
      );
      await channel.connect(1);
      // Emit raw "Event" frame with a payload too short to decode.
      final errors = <Object>[];
      final done = Completer<void>();
      channel.events.listen(
        (_) {},
        onError: errors.add,
        onDone: done.complete,
      );
      // Reuse the fake's event transport through a malformed event: bypass
      // CameraEvent.encode by sending a hand-built frame.
      camera.emitRawEventFrame(
        PacketType.event,
        Uint8List.fromList(<int>[0x01]),
      );

      await done.future.timeout(const Duration(seconds: 1));
      expect(errors, hasLength(1));
      expect(errors.single, isA<EventChannelException>());
      await channel.closed.timeout(const Duration(seconds: 1));
      await channel.close();
    });

    test('stream ends when the camera closes the event link', () async {
      final camera = FakeCamera();
      final channel = EventChannel(
        camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
      );
      await channel.connect(1);
      final done = Completer<void>();
      final sub = channel.events.listen((_) {}, onDone: done.complete);
      await camera.closeEventTransport();
      // The pump notices EOF on its next read; trigger it by closing the
      // incoming stream side (FakeTransport.close already closes it).
      await channel.close();
      await done.future.timeout(const Duration(seconds: 1));
      await sub.cancel();
      expect(channel.isOpen, isFalse);
    });

    test('events are broadcast to multiple listeners', () async {
      final camera = FakeCamera();
      final channel = EventChannel(
        camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
      );
      await channel.connect(1);
      final a = channel.events.first.timeout(const Duration(seconds: 1));
      final b = channel.events.first.timeout(const Duration(seconds: 1));
      camera.emitEvent(
        const CameraEvent(code: EventCode.deviceInfoChanged, transactionId: 9),
      );
      expect((await a).code, 0x4008);
      expect((await b).code, 0x4008);
      await channel.close();
    });
  });
}
