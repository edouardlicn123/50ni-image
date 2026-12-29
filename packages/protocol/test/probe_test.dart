import 'dart:async';
import 'dart:typed_data';

import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

void main() {
  group('frame codec', () {
    test('encodes header as little-endian length + type', () {
      final bytes = encodeFrame(13, const <int>[]);
      expect(bytes, <int>[8, 0, 0, 0, 13, 0, 0, 0]);
    });

    test('decoder reassembles a frame split across chunks', () {
      final frame = encodeFrame(PacketType.operationRequest, <int>[1, 2, 3, 4, 5]);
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
      expect(InitEventRequest.decode(req.encode()).connectionNumber, 0x11223344);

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
      final withoutPhase =
          (ByteWriter()..u16(ResponseCode.ok)..u32(9)).toBytes();
      final b = OperationResponse.decode(withoutPhase);
      expect(b.dataPhase, isNull);
      expect(b.responseCode, 0x2001);
      expect(b.transactionId, 9);
      expect(b.params, isEmpty);
    });
  });

  group('HandshakeProbe', () {
    test('completes full handshake with a random GUID', () async {
      final camera = _FakeCamera();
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
      expect(report.logs.join('\n'), contains('InitCommandAck conn=1'));
      expect(report.logs.join('\n'), contains('OpenSession(1)'));
      expect(report.logs.join('\n'), contains('SDIO_Connect(3,0,0)'));
      expect(camera.operations, <int>[0x1002, 0x9201, 0x9201, 0x9202, 0x9201]);
      expect(camera.initNames, <String>['50ni-image']);
      expect(camera.eventConnectionNumber, 1);
    });

    test('reports InitFail without opening the event channel', () async {
      final camera = _FakeCamera(rejectReason: 1);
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
      final camera = _FakeCamera(sendProbeRequestBeforeOpenSessionReply: true);
      final probe = HandshakeProbe(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
      );

      final report = await probe.run();

      expect(report.ok, isTrue, reason: report.logs.join('\n'));
      expect(camera.probeResponses, greaterThanOrEqualTo(1));
    });

    test('handles a command response split across TCP chunks', () async {
      final camera = _FakeCamera(splitReplies: true);
      final probe = HandshakeProbe(
        openCommand: () => camera.newCommandTransport(),
        openEvent: () => camera.newEventTransport(),
        timeout: const Duration(seconds: 1),
      );

      final report = await probe.run();

      expect(report.ok, isTrue, reason: report.logs.join('\n'));
    });

    test('times out clearly when the camera never answers', () async {
      final camera = _FakeCamera(silent: true);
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
  });
}

/// Minimal in-memory camera speaking enough PTP/IP for the probe.
class _FakeCamera {
  _FakeCamera({
    this.rejectReason,
    this.sendProbeRequestBeforeOpenSessionReply = false,
    this.splitReplies = false,
    this.silent = false,
  });

  final int? rejectReason;
  final bool sendProbeRequestBeforeOpenSessionReply;
  final bool splitReplies;
  final bool silent;

  final List<int> operations = <int>[];
  final List<String> initNames = <String>[];
  int eventTransportsOpened = 0;
  int? eventConnectionNumber;
  int probeResponses = 0;

  _FakeTransport newCommandTransport() {
    final transport = _FakeTransport(_onCommandData);
    _command = transport;
    return transport;
  }

  _FakeTransport newEventTransport() {
    eventTransportsOpened++;
    final transport = _FakeTransport(_onEventData);
    _event = transport;
    return transport;
  }

  final _commandDecoder = PtpIpFrameDecoder();
  final _eventDecoder = PtpIpFrameDecoder();
  _FakeTransport? _command;
  _FakeTransport? _event;

  void _onCommandData(Uint8List data) {
    final transport = _command;
    for (final frame in _commandDecoder.add(data)) {
      switch (frame.type) {
        case PacketType.initCommandRequest:
          if (silent) return;
          final req = InitCommandRequest.decode(frame.payload);
          initNames.add(req.friendlyName);
          if (rejectReason != null) {
            _pushCommand(PacketType.initFail,
                InitFail(reason: rejectReason!).encode());
          } else {
            final ack = InitCommandAck(
              connectionNumber: 1,
              guid: Uint8List.fromList(List<int>.filled(16, 0xAB)),
              friendlyName: 'ILCE-7C',
              protocolVersion: 0x00010000,
            );
            _pushCommand(PacketType.initCommandAck, ack.encode());
          }
        case PacketType.operationRequest:
          final req = OperationRequest.decode(frame.payload);
          operations.add(req.opCode);
          if (sendProbeRequestBeforeOpenSessionReply &&
              req.opCode == OperationCode.openSession) {
            transport?.push(encodeFrame(PacketType.probeRequest, const <int>[]));
          }
          final code = const <int>{0x1002, 0x9201, 0x9202}.contains(req.opCode)
              ? 0x2001
              : 0x2005;
          if (req.opCode == SdioOperationCode.sdioGetExtDeviceInfo) {
            _pushCommand(
              PacketType.startData,
              StartDataPacket(transactionId: req.transactionId, totalDataLength: 4)
                  .encode(),
            );
            _pushCommand(
              PacketType.data,
              DataPacket(
                transactionId: req.transactionId,
                data: Uint8List.fromList(<int>[1, 2, 3, 4]),
              ).encode(),
            );
            _pushCommand(
              PacketType.endData,
              DataPacket(
                transactionId: req.transactionId,
                data: Uint8List(0),
              ).encode(),
            );
          }
          final response = OperationResponse(
            responseCode: code,
            transactionId: req.transactionId,
            dataPhase: 0,
          );
          _pushCommand(PacketType.operationResponse, response.encode());
        case PacketType.probeResponse:
          probeResponses++;
      }
    }
  }

  void _onEventData(Uint8List data) {
    for (final frame in _eventDecoder.add(data)) {
      if (frame.type == PacketType.initEventRequest) {
        final req = InitEventRequest.decode(frame.payload);
        eventConnectionNumber = req.connectionNumber;
        _pushEvent(PacketType.initEventAck, Uint8List(0));
      }
    }
  }

  Future<void> _splitChain = Future<void>.value();

  void _pushCommand(int type, Uint8List payload) {
    final bytes = encodeFrame(type, payload);
    final transport = _command;
    if (transport == null) return;
    if (!splitReplies) {
      transport.push(bytes);
      return;
    }
    // Keep chunk order across queued frames: one frame's tail must not
    // overtake the next frame's head.
    _splitChain = _splitChain.then((_) async {
      transport.push(bytes.sublist(0, 3));
      await Future<void>.delayed(Duration.zero);
      transport.push(bytes.sublist(3));
    });
  }

  void _pushEvent(int type, Uint8List payload) {
    _event?.push(encodeFrame(type, payload));
  }
}

class _FakeTransport implements Transport {
  _FakeTransport(this._onSend);

  final void Function(Uint8List data) _onSend;
  final StreamController<Uint8List> _incoming = StreamController<Uint8List>();
  bool closed = false;

  @override
  Future<void> connect() async {}

  @override
  Future<void> send(Uint8List data) async {
    _onSend(data);
  }

  @override
  Stream<Uint8List> get incoming => _incoming.stream;

  @override
  Future<void> close() async {
    closed = true;
    if (!_incoming.isClosed) unawaited(_incoming.close());
  }

  void push(Uint8List data) {
    if (!_incoming.isClosed) _incoming.add(data);
  }
}
