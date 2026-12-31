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
    this.propertyDatasetBytes,
    this.incrementalPropertyDatasetBytes,
    this.failProperties = false,
    this.busyRejections = 0,
    this.acceptedGuids,
    Map<int, int> controlRejections = const <int, int>{},
    Map<int, int> propertyWriteRejections = const <int, int>{},
    this.onControl,
    this.onPropertyWrite,
    List<int> storageIds = const <int>[],
    Map<int, List<int>> objectHandlesByStorage = const <int, List<int>>{},
    Map<int, Uint8List> objectInfos = const <int, Uint8List>{},
    Map<int, Uint8List> objectPayloads = const <int, Uint8List>{},
  })  : storageIds = List<int>.of(storageIds),
        objectHandlesByStorage = <int, List<int>>{
          for (final entry in objectHandlesByStorage.entries)
            entry.key: List<int>.of(entry.value),
        },
        objectInfos = Map<int, Uint8List>.of(objectInfos),
        objectPayloads = Map<int, Uint8List>.of(objectPayloads),
        controlRejections = Map<int, int>.of(controlRejections),
        propertyWriteRejections = Map<int, int>.of(propertyWriteRejections);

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

  /// Overrides full / incremental `SDIO_GetAllExtDevicePropInfo` DataIn bytes.
  /// Mutable so tests can simulate property changes after a write/control.
  Uint8List? propertyDatasetBytes;
  Uint8List? incrementalPropertyDatasetBytes;

  /// Makes `SDIO_GetAllExtDevicePropInfo` fail with OperationNotSupported.
  final bool failProperties;

  /// Rejects the first N `InitCommandRequest`s with `InitFail reason=1` (busy).
  final int busyRejections;

  /// Per-control-code forced response codes for `SDIO_ControlDevice`.
  final Map<int, int> controlRejections;

  /// Per-property-code forced response codes for `SDIO_SetExtDevicePropValue`.
  final Map<int, int> propertyWriteRejections;

  /// Called after an accepted `SDIO_ControlDevice` with the decoded u16 value.
  final void Function(int controlCode, int value)? onControl;

  /// Called after an accepted `SDIO_SetExtDevicePropValue` with raw DataOut.
  final void Function(int code, Uint8List data)? onPropertyWrite;

  /// When set, only GUIDs in this set receive `InitCommandAck`; others get
  /// `InitFail reason=0` (rejected initiator, mirrors firmware 2.02 pairing).
  final Set<String>? acceptedGuids;

  /// Storage ids returned by `GetStorageIDs`.
  final List<int> storageIds;

  /// Object handles returned by `GetObjectHandles` keyed by storage id.
  final Map<int, List<int>> objectHandlesByStorage;

  /// Encoded `PtpObjectInfo` datasets returned by `GetObjectInfo` keyed by
  /// object handle; unknown handles yield `InvalidObjectHandle (0x2009)`.
  final Map<int, Uint8List> objectInfos;

  /// Raw `GetObject (0x1009)` payloads keyed by object handle (e.g. LiveView
  /// frames at `0xFFFFC002`); unknown handles yield `InvalidObjectHandle`.
  final Map<int, Uint8List> objectPayloads;

  static final Uint8List syntheticExtDeviceInfo =
      Uint8List.fromList(List<int>.generate(16, (i) => i + 1));

  static List<DevicePropertyRecord> syntheticProperties() =>
      <DevicePropertyRecord>[
        DevicePropertyRecord(
          code: DevicePropCode.isoSensitivity,
          dataType: PropertyDataType.uint16,
          getSet: PropertyGetSet.readWrite,
          isEnable: PropertyEnableStatus.enabled,
          defaultValue: 100,
          currentValue: 200,
          formFlag: PropertyFormFlag.enumeration,
          form: PropertyEnumeration(
            setValues: const <Object>[100, 200, 400, 800],
            getSetValues: const <Object>[100, 200, 400, 800, 1600],
          ),
        ),
        const DevicePropertyRecord(
          code: DevicePropCode.liveViewStatus,
          dataType: PropertyDataType.uint16,
          getSet: PropertyGetSet.readWrite,
          isEnable: PropertyEnableStatus.enabled,
          defaultValue: 0,
          currentValue: 1,
        ),
        const DevicePropertyRecord(
          code: DevicePropCode.liveViewUrl,
          dataType: PropertyDataType.string,
          getSet: PropertyGetSet.read,
          isEnable: PropertyEnableStatus.enabled,
          defaultValue: 'http://192.168.122.1:60152/liveviewstream',
          currentValue: 'http://192.168.122.1:60152/liveviewstream',
        ),
        const DevicePropertyRecord(
          code: DevicePropCode.exposureBiasCompensation,
          dataType: PropertyDataType.int32,
          getSet: PropertyGetSet.readWrite,
          isEnable: PropertyEnableStatus.enabled,
          defaultValue: 0,
          currentValue: 0,
          formFlag: PropertyFormFlag.range,
          form: PropertyRange(min: -300, max: 300, step: 10),
        ),
      ];

  static Uint8List syntheticPropertyDataset() =>
      DevicePropertyCodec.encode(syntheticProperties());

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
  final List<Uint8List> initGuids = <Uint8List>[];
  int initRequests = 0;
  int? _busyRemaining;
  final List<OperationRequest> requests = <OperationRequest>[];
  final List<String> initNames = <String>[];

  /// DataOut payloads received per transaction id (e.g. `SDIO_ControlDevice`).
  final Map<int, Uint8List> dataOutByTid = <int, Uint8List>{};

  /// Decoded `SDIO_ControlDevice` calls in arrival order (accepted only).
  final List<ControlCall> controlCalls = <ControlCall>[];

  /// All `SDIO_ControlDevice` attempts, including rejected ones.
  final List<ControlCall> controlAttempts = <ControlCall>[];

  /// Accepted `SDIO_SetExtDevicePropValue` writes in arrival order.
  final List<PropertyWriteCall> propertyWrites = <PropertyWriteCall>[];

  /// `GetPartialObject` requests in arrival order.
  final List<PartialObjectCall> partialObjectCalls = <PartialObjectCall>[];

  /// `SDIO_SetContentsTransferMode` parameter triples in arrival order.
  final List<List<int>> contentsTransferModes = <List<int>>[];

  /// Object handles successfully deleted via `DeleteObject`.
  final List<int> deletedHandles = <int>[];

  final Map<int, BytesBuilder> _pendingDataOut = <int, BytesBuilder>{};
  final Map<int, OperationRequest> _deferredDataOutRequests =
      <int, OperationRequest>{};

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
          initRequests++;
          initGuids.add(req.guid);
          initNames.add(req.friendlyName);
          final hex = guidToHex(req.guid);
          _busyRemaining ??= busyRejections;
          int? rejectReason = rejectInitReason;
          if (rejectReason == null &&
              acceptedGuids != null &&
              !acceptedGuids!.contains(hex)) {
            rejectReason = 0;
          }
          if (rejectReason == null && _busyRemaining! > 0) {
            _busyRemaining = _busyRemaining! - 1;
            rejectReason = 1;
          }
          if (rejectReason != null) {
            _pushCommand(
              PacketType.initFail,
              InitFail(reason: rejectReason).encode(),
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
          if (req.dataPhase == DataPhase.dataOut) {
            _deferredDataOutRequests[req.transactionId] = req;
          } else {
            _respondToCommand(req);
          }
        case PacketType.startData:
          final start = StartDataPacket.decode(frame.payload);
          _pendingDataOut[start.transactionId] = BytesBuilder(copy: false);
        case PacketType.data:
          final data = DataPacket.decode(frame.payload);
          _pendingDataOut[data.transactionId]?.add(data.data);
        case PacketType.endData:
          final end = DataPacket.decode(frame.payload);
          final buffer = _pendingDataOut.remove(end.transactionId);
          buffer?.add(end.data);
          dataOutByTid[end.transactionId] = buffer?.toBytes() ?? end.data;
          final pending = _deferredDataOutRequests.remove(end.transactionId);
          if (pending != null) _respondToCommand(pending);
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
        op == SdioOperationCode.sdioGetExtDeviceInfo ||
        op == SdioOperationCode.sdioGetAllExtDevicePropInfo ||
        op == OperationCode.getStorageIds ||
        op == OperationCode.getObjectHandles ||
        op == SdioOperationCode.sdioControlDevice ||
        op == SdioOperationCode.sdioSetContentsTransferMode ||
        op == SdioOperationCode.sdioFreeObjectHandle) {
      code = ResponseCode.ok;
    } else if (op == SdioOperationCode.sdioSetExtDevicePropValue) {
      final propCode = req.params.isEmpty ? 0 : req.params[0];
      code = propertyWriteRejections[propCode] ?? ResponseCode.ok;
      if (code == ResponseCode.ok) {
        final payload = dataOutByTid[req.transactionId] ?? Uint8List(0);
        propertyWrites.add(PropertyWriteCall(code: propCode, data: payload));
        onPropertyWrite?.call(propCode, payload);
      }
    } else if (op == OperationCode.getPartialObject) {
      final handle = req.params.isEmpty ? 0 : req.params[0];
      final payload = objectPayloads[handle];
      if (payload == null) {
        code = 0x2009;
      } else {
        final offset = req.params.length > 1 ? req.params[1] : 0;
        final size = req.params.length > 2 ? req.params[2] : 0;
        partialObjectCalls.add(
          PartialObjectCall(handle: handle, offset: offset, size: size),
        );
        code = ResponseCode.ok;
        final end = (offset + size).clamp(0, payload.length);
        final slice = offset >= payload.length
            ? Uint8List(0)
            : Uint8List.fromList(payload.sublist(offset, end));
        _sendDataIn(req.transactionId, slice);
      }
    } else if (op == OperationCode.getObjectInfo) {
      final handle = req.params.isEmpty ? 0 : req.params[0];
      code = objectInfos.containsKey(handle) ? ResponseCode.ok : 0x2009;
    } else if (op == OperationCode.getObject) {
      final handle = req.params.isEmpty ? 0 : req.params[0];
      code = objectPayloads.containsKey(handle) ? ResponseCode.ok : 0x2009;
    } else if (op == OperationCode.deleteObject) {
      final handle = req.params.isEmpty ? 0 : req.params[0];
      final known = objectInfos.containsKey(handle) ||
          objectHandlesByStorage.values
              .any((handles) => handles.contains(handle));
      code = known ? ResponseCode.ok : 0x2009;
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

    if (op == SdioOperationCode.sdioGetAllExtDevicePropInfo) {
      if (failProperties) code = 0x2005;
      if (code == ResponseCode.ok) {
        final incremental = req.params.isNotEmpty && req.params[0] == 1;
        final bytes = incremental
            ? (incrementalPropertyDatasetBytes ?? syntheticPropertyDataset())
            : (propertyDatasetBytes ?? syntheticPropertyDataset());
        _sendDataIn(req.transactionId, bytes);
      }
    }
    if (op == SdioOperationCode.sdioGetExtDeviceInfo) {
      extDeviceInfoRequested = true;
      if (failExtDeviceInfo) code = 0x2005;
      if (code == ResponseCode.ok) {
        _sendDataIn(req.transactionId, syntheticExtDeviceInfo);
      }
    }
    if (op == OperationCode.getStorageIds && code == ResponseCode.ok) {
      _sendDataIn(req.transactionId, _encodeU32List(storageIds));
    }
    if (op == OperationCode.getObjectHandles && code == ResponseCode.ok) {
      final storageId = req.params.isEmpty ? 0 : req.params[0];
      final handles = objectHandlesByStorage[storageId] ?? const <int>[];
      _sendDataIn(req.transactionId, _encodeU32List(handles));
    }
    if (op == OperationCode.getObjectInfo && code == ResponseCode.ok) {
      _sendDataIn(req.transactionId, objectInfos[req.params[0]]!);
    }
    if (op == OperationCode.getObject && code == ResponseCode.ok) {
      _sendDataIn(req.transactionId, objectPayloads[req.params[0]]!);
    }
    if (op == OperationCode.deleteObject && code == ResponseCode.ok) {
      final handle = req.params[0];
      deletedHandles.add(handle);
      objectInfos.remove(handle);
      for (final handles in objectHandlesByStorage.values) {
        handles.remove(handle);
      }
    }
    if (op == SdioOperationCode.sdioControlDevice) {
      final controlCode = req.params.isEmpty ? 0 : req.params[0];
      final payload = dataOutByTid[req.transactionId] ?? Uint8List(0);
      final call = ControlCall(controlCode: controlCode, data: payload);
      controlAttempts.add(call);
      if (controlRejections.containsKey(controlCode)) {
        code = controlRejections[controlCode]!;
      }
      if (code == ResponseCode.ok) {
        controlCalls.add(call);
        onControl?.call(controlCode, call.value ?? 0);
      }
    }
    if (op == SdioOperationCode.sdioSetContentsTransferMode &&
        code == ResponseCode.ok) {
      contentsTransferModes.add(List<int>.of(req.params));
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

  Uint8List _encodeU32List(List<int> values) {
    final w = ByteWriter()..u32(values.length);
    for (final value in values) {
      w.u32(value);
    }
    return w.toBytes();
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

/// One `SDIO_ControlDevice (0x9207)` request captured by [FakeCamera].
class PropertyWriteCall {
  const PropertyWriteCall({required this.code, required this.data});

  final int code;
  final Uint8List data;
}

class PartialObjectCall {
  const PartialObjectCall({
    required this.handle,
    required this.offset,
    required this.size,
  });

  final int handle;
  final int offset;
  final int size;
}

class ControlCall {
  const ControlCall({required this.controlCode, required this.data});

  final int controlCode;
  final Uint8List data;

  /// Little-endian u16 DataOut value (button Up=1 / Down=2), when present.
  int? get value {
    if (data.isEmpty) return null;
    if (data.length >= 2) return data[0] | (data[1] << 8);
    return data[0];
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
