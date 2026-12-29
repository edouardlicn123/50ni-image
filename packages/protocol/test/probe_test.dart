import 'dart:typed_data';

import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

import 'support/fake_camera.dart';

void main() {
  group('frame codec', () {
    test('encodes header as little-endian length + type', () {
      final bytes = encodeFrame(13, const <int>[]);
      expect(bytes, <int>[8, 0, 0, 0, 13, 0, 0, 0]);
    });

    test('decoder reassembles a frame split across chunks', () {
      final frame =
          encodeFrame(PacketType.operationRequest, <int>[1, 2, 3, 4, 5]);
      final decoder = PtpIpFrameDecoder();
      expect(decoder.add(frame.sublist(0, 3)), isEmpty);
      expect(decoder.hasPartialFrame, isTrue);
      expect(decoder.add(frame.sublist(3, 9)), isEmpty);
      final out = decoder.add(frame.sublist(9));
      expect(out, hasLength(1));
      expect(out.single.type, PacketType.operationRequest);
      expect(out.single.payload, <int>[1, 2, 3, 4, 5]);
      expect(decoder.hasPartialFrame, isFalse);
    });

    test('decoder splits coalesced frames and rejects bad length', () {
      final a = encodeFrame(13, const <int>[]);
      final b = encodeFrame(14, const <int>[]);
      final decoder = PtpIpFrameDecoder();
      final frames = decoder.add(<int>[...a, ...b]);
      expect(frames.map((f) => f.type), <int>[13, 14]);

      expect(
        () => PtpIpFrameDecoder().add(<int>[4, 0, 0, 0, 1, 0, 0, 0]),
        throwsA(isA<ProtocolFormatException>()),
      );
    });
  });

  group('packet payload codecs', () {
    test('InitCommandRequest roundtrip carries UTF-16LE name and version', () {
      final guid = Uint8List.fromList(List<int>.generate(16, (i) => i));
      final encoded =
          InitCommandRequest(guid: guid, friendlyName: '50ni').encode();
      // 16 GUID + (4 chars + NUL) * 2 + 4 version
      expect(encoded.length, 16 + 10 + 4);
      expect(encoded.sublist(16, 20), <int>[0x35, 0x00, 0x30, 0x00]); // "50"
      expect(encoded.sublist(encoded.length - 4),
          <int>[0x00, 0x00, 0x01, 0x00]); // 0x00010000 LE

      final decoded = InitCommandRequest.decode(encoded);
      expect(decoded.guid, guid);
      expect(decoded.friendlyName, '50ni');
      expect(decoded.protocolVersion, 0x00010000);
    });

    test('InitCommandAck decodes with and without NUL terminator', () {
      final guid = Uint8List(16);
      for (final terminate in <bool>[false, true]) {
        final w = ByteWriter()
          ..u32(7)
          ..bytes(guid)
          ..utf16le('ILCE-7C', nulTerminated: terminate)
          ..u32(0x00010000);
        final ack = InitCommandAck.decode(w.toBytes());
        expect(ack.connectionNumber, 7);
        expect(ack.guid, guid);
        expect(ack.friendlyName, 'ILCE-7C');
        expect(ack.protocolVersion, 0x00010000);
      }
    });

    test('InitEventRequest / InitFail codecs', () {
      final req = InitEventRequest(connectionNumber: 0x11223344);
      expect(req.encode(), <int>[0x44, 0x33, 0x22, 0x11]);
      expect(
          InitEventRequest.decode(req.encode()).connectionNumber, 0x11223344);

      final fail = InitFail(reason: 1);
      expect(InitFail.decode(fail.encode()).reason, 1);
      expect(initFailReasonName(1), 'Busy');
    });

    test('OperationRequest roundtrip with parameters', () {
      const req = OperationRequest(
        dataPhase: DataPhase.noDataOrDataIn,
        opCode: SdioOperationCode.sdioConnect,
        transactionId: 3,
        params: <int>[1, 0, 0],
      );
      final bytes = req.encode();
      expect(bytes.length, 4 + 2 + 4 + 12);
      final decoded = OperationRequest.decode(bytes);
      expect(decoded.dataPhase, 1);
      expect(decoded.opCode, 0x9201);
      expect(decoded.transactionId, 3);
      expect(decoded.params, <int>[1, 0, 0]);
    });

    test('OperationResponse decodes both layouts', () {
      // With leading dataPhaseInfo (ISO 15740 layout, value 0..2).
      final withPhase = (ByteWriter()
            ..u32(0)
            ..u16(ResponseCode.ok)
            ..u32(9)
            ..u32(42))
          .toBytes();
      final a = OperationResponse.decode(withPhase);
      expect(a.dataPhase, 0);
      expect(a.responseCode, 0x2001);
      expect(a.transactionId, 9);
      expect(a.params, <int>[42]);

      // Without dataPhaseInfo (short layout used by the reference fixture).
      final withoutPhase = (ByteWriter()
            ..u16(ResponseCode.ok)
            ..u32(9))
          .toBytes();
      final b = OperationResponse.decode(withoutPhase);
      expect(b.dataPhase, isNull);
      expect(b.responseCode, 0x2001);
      expect(b.transactionId, 9);
      expect(b.params, isEmpty);
    });
  });

  group('DeviceInfo', () {
    test('roundtrips standard dataset with PTP strings and arrays', () {
      final info = FakeCamera.syntheticDeviceInfo();
      final bytes = info.encode();
      final decoded = DeviceInfo.decode(bytes);
      expect(decoded.standardVersion, 0x0064);
      expect(decoded.vendorExtensionId, 0x0000000B);
      expect(decoded.vendorExtensionDesc, 'Sony PTP Extension');
      expect(decoded.operationsSupported, info.operationsSupported);
      expect(decoded.devicePropertiesSupported, info.devicePropertiesSupported);
      expect(decoded.manufacturer, 'SONY');
      expect(decoded.model, 'ILCE-7C');
      expect(decoded.deviceVersion, '2.03');
      expect(decoded.serialNumber, '0000001');
    });

    test('decodes empty PTP strings and ignores trailing bytes', () {
      final bytes = (ByteWriter()
            ..u16(0x0064)
            ..u32(0)
            ..u16(0)
            ..u8(0) // empty vendorExtensionDesc
            ..u16(0)
            ..u32(0) // operations
            ..u32(0) // events
            ..u32(0) // properties
            ..u32(0) // capture formats
            ..u32(0) // image formats
            ..u8(0) // manufacturer
            ..ptpString('Model')
            ..u8(0)
            ..u8(0)
            ..u8(0xEE) // trailing extension byte
            ..u16(0))
          .toBytes();
      final decoded = DeviceInfo.decode(bytes);
      expect(decoded.vendorExtensionDesc, '');
      expect(decoded.manufacturer, '');
      expect(decoded.model, 'Model');
      expect(decoded.deviceVersion, '');
    });
  });

  group('HandshakeProbe', () {
    test('completes full handshake with a random GUID', () async {
      final camera = FakeCamera();
      final probe = HandshakeProbe(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        friendlyName: '50ni-image',
        timeout: const Duration(seconds: 1),
      );

      final report = await probe.run();

      expect(report.ok, isTrue, reason: report.logs.join('\n'));
      expect(report.connectionNumber, 1);
      expect(report.cameraName, 'ILCE-7C');
      expect(report.deviceModel, 'ILCE-7C');
      expect(report.deviceVersion, '2.03');
      expect(report.propertyCount, 4);
      expect(report.writablePropertyCount, 3);
      expect(report.logs.join('\n'), contains('InitCommandAck conn=1'));
      expect(report.logs.join('\n'), contains('OpenSession(1)'));
      expect(report.logs.join('\n'), contains('SDIO_Connect(3,0,0)'));
      final logText = report.logs.join('\n');
      expect(logText, contains('属性表：4 项（可写 3'));
      expect(
        logText,
        contains(
            '0xD21E ISO Sensitivity = 200 [UINT16, GetSet, True, enum 4/5]'),
      );
      expect(logText, contains('0xD221 LiveView Status = 1'));
      expect(
        camera.operations,
        <int>[0x1002, 0x9201, 0x9201, 0x9202, 0x9201, 0x1001, 0x9209, 0x1003],
      );
      expect(camera.initNames, <String>['50ni-image']);
      expect(camera.eventConnectionNumber, 1);
    });

    test('reports InitFail without opening the event channel', () async {
      final camera = FakeCamera(rejectInitReason: 1);
      final probe = HandshakeProbe(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
      );

      final report = await probe.run();

      expect(report.ok, isFalse);
      expect(report.stage, 'InitFail');
      expect(report.logs.join('\n'), contains('InitFail reason=1 (Busy)'));
      expect(camera.eventTransportsOpened, 0);
    });

    test('answers ProbeRequest while waiting for a transaction', () async {
      final camera = FakeCamera(sendProbeRequestOnEvent: true);
      final probe = HandshakeProbe(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
      );

      final report = await probe.run();

      expect(report.ok, isTrue, reason: report.logs.join('\n'));
      expect(camera.commandProbeResponses, greaterThanOrEqualTo(1));
      expect(camera.eventProbeResponses, greaterThanOrEqualTo(1));
    });

    test('handles a command response split across TCP chunks', () async {
      final camera = FakeCamera(splitReplies: true);
      final probe = HandshakeProbe(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
      );

      final report = await probe.run();

      expect(report.ok, isTrue, reason: report.logs.join('\n'));
    });

    test('times out clearly when the camera never answers', () async {
      final camera = FakeCamera(silent: true);
      final probe = HandshakeProbe(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(milliseconds: 150),
      );

      final report = await probe.run();

      expect(report.ok, isFalse);
      expect(report.stage, 'InitCommandRequest');
      expect(report.logs.last, contains('超时'));
    });

    test('skips GetDeviceInfo when unsupported but still succeeds', () async {
      final camera = FakeCamera(supportDeviceInfo: false);
      final probe = HandshakeProbe(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
      );

      final report = await probe.run();

      expect(report.ok, isTrue, reason: report.logs.join('\n'));
      expect(report.deviceModel, isNull);
      expect(report.logs.join('\n'), contains('GetDeviceInfo 失败（已忽略）'));
    });

    test('reports SessionException stage when SDIO init is rejected', () async {
      final camera = FakeCamera(failExtDeviceInfo: true);
      final probe = HandshakeProbe(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
      );

      final report = await probe.run();

      expect(report.ok, isFalse);
      expect(report.stage, 'SDIO_GetExtDeviceInfo');
      expect(report.logs.join('\n'), contains('OperationNotSupported'));
    });
  });
}
