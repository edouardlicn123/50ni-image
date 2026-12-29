import 'dart:async';
import 'dart:typed_data';

import 'package:protocol/protocol.dart';

/// Minimal in-memory camera speaking enough PTP/IP for protocol tests.
class FakeCamera {
  FakeCamera({
    this.rejectInitReason,
    this.silent = false,
    this.splitReplies = false,
    this.supportDeviceInfo = true,
    this.deviceInfoBytes,
    this.sendProbeRequestOnEvent = false,
    this.failExtDeviceInfo = false,
    this.silentEventInitAck = false,
    this.rejections = const <int, int>{},
    this.connectPhase3Code,
    this.connectionNumber = 1,
  });

  final int? rejectInitReason;
  final bool silent;
  final bool splitReplies;
  final bool supportDeviceInfo;

  /// Overrides the encoded `DeviceInfo` payload returned by `GetDeviceInfo`.
  final Uint8List? deviceInfoBytes;

  final bool sendProbeRequestOnEvent;

  /// Makes `SDIO_GetExtDeviceInfo` fail with `OperationNotSupported`, which in
  /// turn makes `SDIO_Connect(3)` fail with Sony `0xA101` (wrong order).
  final bool failExtDeviceInfo;
  final bool silentEventInitAck;

  /// Per-opcode forced response codes.
  final Map<int, int> rejections;

  /// Forced response code for `SDIO_Connect` phase 3 only.
  final int? connectPhase3Code;
  final int connectionNumber;

  static final Uint8List syntheticExtDeviceInfo =
      Uint8List.fromList(List<int>.generate(16, (i) => i + 1));

  static DeviceInfo syntheticDeviceInfo() => const DeviceInfo(
        standardVersion: 0x0064,
        vendorExtensionId: 0x0000000B,
        vendorExtensionVersion: 0x0100,
        vendorExtensionDesc: 'Sony PTP Extension',
        functionalMode: 0,
        operationsSupported: <int>[
          0x1001,
          0x1002,
          0x1003,
          0x9201,
          0x9202,
          0x9209
        ],
        eventsSupported: <int>[0x4004, 0xC203],
        devicePropertiesSupported: <int>[0x5001, 0x5007, 0xD21E],
        captureFormats: <int>[0x3801],
        imageFormats: <int>[0x3801, 0x3000],
        manufacturer: 'SONY',
        model: 'ILCE-7C',
        deviceVersion: '2.03',
        serialNumber: '0000001',
      );

  final List<int> operations = <int>[];
  final List<OperationRequest> requests = <OperationRequest>[];
  final List<String> initNames = <String>[];
  int eventTransportsOpened = 0;
  int? eventConnectionNumber;
  int commandProbeResponses = 0;
  int eventProbeResponses = 0;
  bool extDeviceInfoRequested = false;
  int? activeSessionId;

  bool get commandClosed => _command?.closed ?? false;
  bool get eventClosed => _event?.closed ?? false;

  Future<void> closeEventTransport() async => _event?.close();

  final PtpIpFrameDecoder _commandDecoder = PtpIpFrameDecoder();
  final PtpIpFrameDecoder _eventDecoder = PtpIpFrameDecoder();
  FakeTransport? _command;
  FakeTransport? _event;
  Future<void> _sendChain = Future<void>.value();

  FakeTransport newCommandTransport() {
    final transport = FakeTransport(_onCommandData);
    _command = transport;
    return transport;
  }

  FakeTransport newEventTransport() {
    eventTransportsOpened++;
    final transport = FakeTransport(_onEventData);
    _event = transport;
    return transport;
  }

  /// Pushes a decoded event on the event channel (test helper).
  void emitEvent(CameraEvent event) {
    _pushEvent(PacketType.event, event.encode());
  }

  void emitEventAfterClose(CameraEvent event) {
    scheduleMicrotask(() => emitEvent(event));
  }

  /// Pushes an arbitrary frame on the event channel (test helper).
  void emitRawEventFrame(int type, Uint8List payload) {
    _pushEvent(type, payload);
  }

  void _onCommandData(Uint8List data) {
    for (final frame in _commandDecoder.add(data)) {
      switch (frame.type) {
        case PacketType.initCommandRequest:
          if (silent) return;
          final req = InitCommandRequest.decode(frame.payload);
          initNames.add(req.friendlyName);
          if (rejectInitReason != null) {
            _pushCommand(
              PacketType.initFail,
              InitFail(reason: rejectInitReason!).encode(),
            );
          } else {
            final ack = InitCommandAck(
              connectionNumber: connectionNumber,
              guid: Uint8List.fromList(List<int>.filled(16, 0xAB)),
              friendlyName: 'ILCE-7C',
              protocolVersion: 0x00010000,
            );
            _pushCommand(PacketType.initCommandAck, ack.encode());
          }
        case PacketType.operationRequest:
          if (silent) return;
          final req = OperationRequest.decode(frame.payload);
          operations.add(req.opCode);
          requests.add(req);
          _respondToCommand(req);
        case PacketType.probeResponse:
          commandProbeResponses++;
      }
    }
  }

  void _respondToCommand(OperationRequest req) {
    final op = req.opCode;
    if (sendProbeRequestOnEvent && op == OperationCode.openSession) {
      _command?.push(encodeFrame(PacketType.probeRequest, const <int>[]));
    }

    if (op == OperationCode.closeSession) {
      _pushResponse(req, ResponseCode.ok);
      return;
    }
    if (op == OperationCode.openSession ||
        op == SdioOperationCode.sdioOpenSession) {
      activeSessionId = req.params.isEmpty ? 1 : req.params.first;
    }

    int code;
    if (rejections.containsKey(op)) {
      code = rejections[op]!;
    } else if (op == OperationCode.getDeviceInfo) {
      code = supportDeviceInfo ? ResponseCode.ok : 0x2005;
    } else if (op == OperationCode.openSession ||
        op == SdioOperationCode.sdioOpenSession ||
        op == SdioOperationCode.sdioConnect ||
        op == SdioOperationCode.sdioGetExtDeviceInfo) {
      code = ResponseCode.ok;
    } else {
      code = 0x2005;
    }

    if (op == SdioOperationCode.sdioConnect &&
        req.params.isNotEmpty &&
        req.params[0] == 3) {
      if (connectPhase3Code != null) {
        code = connectPhase3Code!;
      } else if (!extDeviceInfoRequested) {
        // Mirrors the A7C 2.03 observation: Connect(3) before
        // GetExtDeviceInfo(300) yields Sony 0xA101.
        code = 0xA101;
      }
    }

    if (op == SdioOperationCode.sdioGetExtDeviceInfo) {
      extDeviceInfoRequested = true;
      if (failExtDeviceInfo) code = 0x2005;
      if (code == ResponseCode.ok) {
        _sendDataIn(req.transactionId, syntheticExtDeviceInfo);
      }
    }
    if (op == OperationCode.getDeviceInfo && code == ResponseCode.ok) {
      final bytes = deviceInfoBytes ?? syntheticDeviceInfo().encode();
      _sendDataIn(req.transactionId, bytes);
    }
    if (op == SdioOperationCode.sdioConnect &&
        req.params.isNotEmpty &&
        req.params[0] == 3 &&
        code == ResponseCode.ok) {
      _sendDataIn(req.transactionId, Uint8List(8));
    }
    _pushResponse(req, code);
  }

  void _sendDataIn(int tid, Uint8List data) {
    _pushCommand(
      PacketType.startData,
      StartDataPacket(transactionId: tid, totalDataLength: data.length)
          .encode(),
    );
    _pushCommand(
      PacketType.data,
      DataPacket(transactionId: tid, data: data).encode(),
    );
    _pushCommand(
      PacketType.endData,
      DataPacket(transactionId: tid, data: Uint8List(0)).encode(),
    );
  }

  void _pushResponse(OperationRequest req, int code) {
    final response = OperationResponse(
      responseCode: code,
      transactionId: req.transactionId,
      dataPhase: 0,
    );
    _pushCommand(PacketType.operationResponse, response.encode());
  }

  void _onEventData(Uint8List data) {
    for (final frame in _eventDecoder.add(data)) {
      if (frame.type == PacketType.initEventRequest) {
        final req = InitEventRequest.decode(frame.payload);
        eventConnectionNumber = req.connectionNumber;
        if (silentEventInitAck) continue;
        _pushEvent(PacketType.initEventAck, Uint8List(0));
        if (sendProbeRequestOnEvent) {
          _pushEvent(PacketType.probeRequest, Uint8List(0));
        }
      } else if (frame.type == PacketType.probeResponse) {
        eventProbeResponses++;
      }
    }
  }

  void _pushCommand(int type, Uint8List payload) {
    final bytes = encodeFrame(type, payload);
    final transport = _command;
    if (transport == null) return;
    if (!splitReplies) {
      transport.push(bytes);
      return;
    }
    _sendChain = _sendChain.then((_) async {
      transport.push(bytes.sublist(0, 3));
      await Future<void>.delayed(Duration.zero);
      transport.push(bytes.sublist(3));
    });
  }

  void _pushEvent(int type, Uint8List payload) {
    _event?.push(encodeFrame(type, payload));
  }
}

class FakeTransport implements Transport {
  FakeTransport(this._onSend);

  final void Function(Uint8List data) _onSend;
  final StreamController<Uint8List> _incoming = StreamController<Uint8List>();
  bool closed = false;

  @override
  Future<void> connect() async {}

  @override
  Future<void> send(Uint8List data) async {
    if (closed) throw StateError('transport closed');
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
