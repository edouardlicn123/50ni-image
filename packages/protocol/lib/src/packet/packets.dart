import 'dart:typed_data';

import 'frame.dart';

/// Protocol version used in Init packets (`0x00010000` = 1.0).
const int ptpIpProtocolVersion = 0x00010000;

/// PTP/IP standard operation codes used by the handshake.
abstract final class OperationCode {
  static const int getDeviceInfo = 0x1001;
  static const int openSession = 0x1002;
  static const int closeSession = 0x1003;
  static const int getStorageIds = 0x1004;
  static const int getObjectHandles = 0x1007;
  static const int getObjectInfo = 0x1008;
  static const int getObject = 0x1009;
  static const int deleteObject = 0x100B;
  static const int getPartialObject = 0x101B;
}

/// Sony SDIO operation codes used by the handshake and diagnostics.
abstract final class SdioOperationCode {
  static const int sdioConnect = 0x9201;
  static const int sdioGetExtDeviceInfo = 0x9202;
  static const int sdioSetExtDevicePropValue = 0x9205;
  static const int sdioControlDevice = 0x9207;
  static const int sdioGetAllExtDevicePropInfo = 0x9209;
  static const int sdioFreeObjectHandle = 0x920C;
  static const int sdioOpenSession = 0x9210;
  static const int sdioSetContentsTransferMode = 0x9212;
}

/// Slots under `SDIO_ControlDevice (0x9207)` (`EnumControlCode`).
abstract final class ControlCode {
  static const int s1Button = 0xD2C1;
  static const int s2Button = 0xD2C2;
  static const int requestOneShooting = 0xD2C7;
  static const int movieRecButton = 0xD2C8;
}

/// Values sent in the DataOut payload of `SDIO_ControlDevice` (u16 LE for
/// buttons): press = [buttonDown], release = [buttonUp].
abstract final class ControlValue {
  static const int buttonUp = 1;
  static const int buttonDown = 2;
}

/// PTP/IP data phase info value carried by OperationRequest.
abstract final class DataPhase {
  static const int unknown = 0;
  static const int noDataOrDataIn = 1;
  static const int dataOut = 2;
}

/// Standard PTP response codes referenced by the probe.
abstract final class ResponseCode {
  static const int ok = 0x2001;
}

String responseCodeName(int code) => switch (code) {
      0x2001 => 'OK',
      0x2002 => 'GeneralError',
      0x2003 => 'SessionNotOpen',
      0x2004 => 'InvalidTransactionID',
      0x2005 => 'OperationNotSupported',
      0x2006 => 'ParameterNotSupported',
      0x2007 => 'IncompleteTransfer',
      0x2008 => 'InvalidStorageID',
      0x2009 => 'InvalidObjectHandle',
      0x200A => 'DevicePropNotSupported',
      0x200F => 'AccessDenied',
      0x2013 => 'StoreNotAvailable',
      0x2017 => 'DeviceBusy(0x2017)',
      0x2019 => 'DeviceBusy',
      0x201D => 'InvalidParameter',
      0x201F => 'TransactionCanceled',
      0xA803 => 'Sony(A803, InvalidObjectPropValue)',
      0xA101 => 'Sony(A101)',
      0xA102 => 'Sony(A102, retryable)',
      0xA103 => 'Sony(A103)',
      _ => 'Unknown(0x${code.toRadixString(16).padLeft(4, '0')})',
    };

String initFailReasonName(int reason) => switch (reason) {
      0 => 'RejectedInitiator',
      1 => 'Busy',
      2 => 'Unspecified',
      _ => 'Unknown($reason)',
    };

/// Little-endian payload builder.
class ByteWriter {
  final BytesBuilder _out = BytesBuilder(copy: false);

  void u8(int value) => _out.addByte(value & 0xFF);

  void u16(int value) {
    final b = ByteData(2)..setUint16(0, value, Endian.little);
    _out.add(b.buffer.asUint8List());
  }

  void u32(int value) {
    final b = ByteData(4)..setUint32(0, value, Endian.little);
    _out.add(b.buffer.asUint8List());
  }

  void u64(int value) {
    final b = ByteData(8)..setUint64(0, value, Endian.little);
    _out.add(b.buffer.asUint8List());
  }

  void bytes(List<int> value) => _out.add(value);

  /// PTP string: `u8 unit count` (including a trailing NUL) + UTF-16LE units.
  /// An empty string encodes as a single `0` count byte.
  void ptpString(String value) {
    final units = value.codeUnits;
    if (units.isEmpty) {
      u8(0);
      return;
    }
    u8(units.length + 1);
    for (final unit in units) {
      u16(unit);
    }
    u16(0);
  }

  /// `u32 count` followed by `count` 16-bit values (PTP `AUInt16`).
  void u16Array(List<int> values) {
    u32(values.length);
    for (final v in values) {
      u16(v);
    }
  }

  /// UTF-16LE string; [nulTerminated] appends `0x0000`.
  void utf16le(String value, {bool nulTerminated = true}) {
    for (final unit in value.codeUnits) {
      u16(unit);
    }
    if (nulTerminated) u16(0);
  }

  Uint8List toBytes() => _out.toBytes();
}

/// Little-endian payload reader with bounds checks.
class ByteReader {
  ByteReader(this._bytes) : _data = ByteData.sublistView(_bytes);

  final Uint8List _bytes;
  final ByteData _data;
  int _offset = 0;

  int get offset => _offset;
  int get remaining => _bytes.length - _offset;

  void _need(int count, String what) {
    if (remaining < count) {
      throw ProtocolFormatException(
        'truncated $what: need $count bytes, have $remaining',
        offset: _offset,
      );
    }
  }

  int u8([String what = 'u8']) {
    _need(1, what);
    final v = _bytes[_offset];
    _offset += 1;
    return v;
  }

  int u16([String what = 'u16']) {
    _need(2, what);
    final v = _data.getUint16(_offset, Endian.little);
    _offset += 2;
    return v;
  }

  int u32([String what = 'u32']) {
    _need(4, what);
    final v = _data.getUint32(_offset, Endian.little);
    _offset += 4;
    return v;
  }

  int u64([String what = 'u64']) {
    _need(8, what);
    final v = _data.getUint64(_offset, Endian.little);
    _offset += 8;
    return v;
  }

  Uint8List bytes(int count, [String what = 'bytes']) {
    _need(count, what);
    final v = Uint8List.sublistView(_bytes, _offset, _offset + count);
    _offset += count;
    return v;
  }

  /// Reads UTF-16LE up to the end of the buffer, stopping at a NUL unit.
  String utf16leRest([String what = 'string']) {
    final units = <int>[];
    while (remaining >= 2) {
      final unit = u16(what);
      if (unit == 0) break;
      units.add(unit);
    }
    return String.fromCharCodes(units);
  }

  /// Reads a PTP string: `u8 unit count` (0 = empty) + UTF-16LE units.
  String ptpString([String what = 'PTP string']) {
    final count = u8('$what length');
    if (count == 0) return '';
    final units = <int>[];
    for (var i = 0; i < count; i++) {
      final unit = u16(what);
      if (unit == 0) continue;
      units.add(unit);
    }
    return String.fromCharCodes(units);
  }

  /// Reads `u32 count` followed by `count` u16 values (PTP `AUInt16`).
  List<int> u16Array([String what = 'u16 array']) {
    final count = u32('$what count');
    if (count > remaining ~/ 2) {
      throw ProtocolFormatException(
        'truncated $what: declared $count entries, have ${remaining ~/ 2}',
        offset: _offset,
      );
    }
    return List<int>.generate(count, (_) => u16(what), growable: false);
  }

  /// Reads `u32 count` followed by `count` u32 values.
  List<int> u32Array([String what = 'u32 array']) {
    final count = u32('$what count');
    if (count > remaining ~/ 4) {
      throw ProtocolFormatException(
        'truncated $what: declared $count entries, have ${remaining ~/ 4}',
        offset: _offset,
      );
    }
    return List<int>.generate(count, (_) => u32(what), growable: false);
  }

  void expectEnd(String what) {
    if (remaining != 0) {
      throw ProtocolFormatException(
        '$what has $remaining trailing bytes',
        offset: _offset,
      );
    }
  }
}

/// `InitCommandRequest` (packet type 1) payload.
class InitCommandRequest {
  const InitCommandRequest({
    required this.guid,
    required this.friendlyName,
    this.protocolVersion = ptpIpProtocolVersion,
  });

  final Uint8List guid;
  final String friendlyName;
  final int protocolVersion;

  Uint8List encode() {
    if (guid.length != 16) {
      throw ProtocolFormatException(
          'GUID must be 16 bytes, got ${guid.length}');
    }
    final w = ByteWriter()
      ..bytes(guid)
      ..utf16le(friendlyName)
      ..u32(protocolVersion);
    return w.toBytes();
  }

  static InitCommandRequest decode(Uint8List payload) {
    final r = ByteReader(payload);
    final guid = Uint8List.fromList(r.bytes(16, 'initiator GUID'));
    final name = r.utf16leRest('friendly name');
    final version = r.u32('protocol version');
    r.expectEnd('InitCommandRequest');
    return InitCommandRequest(
      guid: guid,
      friendlyName: name,
      protocolVersion: version,
    );
  }
}

/// `InitCommandAck` (packet type 2) payload.
class InitCommandAck {
  const InitCommandAck({
    required this.connectionNumber,
    required this.guid,
    required this.friendlyName,
    required this.protocolVersion,
  });

  final int connectionNumber;
  final Uint8List guid;
  final String friendlyName;
  final int protocolVersion;

  Uint8List encode() {
    if (guid.length != 16) {
      throw ProtocolFormatException(
          'GUID must be 16 bytes, got ${guid.length}');
    }
    final w = ByteWriter()
      ..u32(connectionNumber)
      ..bytes(guid)
      ..utf16le(friendlyName, nulTerminated: false)
      ..u32(protocolVersion);
    return w.toBytes();
  }

  static InitCommandAck decode(Uint8List payload) {
    final r = ByteReader(payload);
    final connectionNumber = r.u32('connection number');
    final guid = Uint8List.fromList(r.bytes(16, 'responder GUID'));
    // friendlyName is UTF-16LE up to a NUL (optional) or up to the trailing
    // 4-byte protocol version; parse by length so both forms work.
    final nameStart = r.offset;
    final nameEnd = payload.length - 4;
    if (nameEnd < nameStart) {
      throw ProtocolFormatException('truncated InitCommandAck');
    }
    final data = ByteData.sublistView(payload);
    final units = <int>[];
    for (var i = nameStart; i + 1 < nameEnd; i += 2) {
      final unit = data.getUint16(i, Endian.little);
      if (unit == 0) break;
      units.add(unit);
    }
    final version = data.getUint32(nameEnd, Endian.little);
    return InitCommandAck(
      connectionNumber: connectionNumber,
      guid: guid,
      friendlyName: String.fromCharCodes(units),
      protocolVersion: version,
    );
  }
}

/// `InitEventRequest` (packet type 3) payload.
class InitEventRequest {
  const InitEventRequest({required this.connectionNumber});

  final int connectionNumber;

  Uint8List encode() => (ByteWriter()..u32(connectionNumber)).toBytes();

  static InitEventRequest decode(Uint8List payload) {
    final r = ByteReader(payload);
    final n = r.u32('connection number');
    r.expectEnd('InitEventRequest');
    return InitEventRequest(connectionNumber: n);
  }
}

/// `InitFail` (packet type 5) payload.
class InitFail {
  const InitFail({required this.reason});

  final int reason;

  Uint8List encode() => (ByteWriter()..u32(reason)).toBytes();

  static InitFail decode(Uint8List payload) {
    final r = ByteReader(payload);
    final reason = r.u32('init fail reason');
    r.expectEnd('InitFail');
    return InitFail(reason: reason);
  }
}

/// `OperationRequest` (packet type 6) payload.
class OperationRequest {
  const OperationRequest({
    required this.dataPhase,
    required this.opCode,
    required this.transactionId,
    this.params = const <int>[],
  });

  final int dataPhase;
  final int opCode;
  final int transactionId;
  final List<int> params;

  Uint8List encode() {
    final w = ByteWriter()
      ..u32(dataPhase)
      ..u16(opCode)
      ..u32(transactionId);
    for (final p in params) {
      w.u32(p);
    }
    return w.toBytes();
  }

  static OperationRequest decode(Uint8List payload) {
    final r = ByteReader(payload);
    final dataPhase = r.u32('data phase');
    final opCode = r.u16('operation code');
    final tid = r.u32('transaction id');
    final params = <int>[];
    while (r.remaining >= 4) {
      params.add(r.u32('parameter'));
    }
    r.expectEnd('OperationRequest');
    return OperationRequest(
      dataPhase: dataPhase,
      opCode: opCode,
      transactionId: tid,
      params: params,
    );
  }
}

/// `OperationResponse` (packet type 7) payload.
///
/// Two layouts exist in the wild: with a leading `u32 dataPhaseInfo`
/// (ISO 15740 PTP/IP) and without it. The decoder accepts both; the leading
/// field is only treated as dataPhaseInfo when its value is 0..2.
class OperationResponse {
  const OperationResponse({
    required this.responseCode,
    required this.transactionId,
    this.dataPhase,
    this.params = const <int>[],
  });

  final int responseCode;
  final int transactionId;
  final int? dataPhase;
  final List<int> params;

  Uint8List encode({bool includeDataPhase = true}) {
    final w = ByteWriter();
    if (includeDataPhase) w.u32(dataPhase ?? 0);
    w
      ..u16(responseCode)
      ..u32(transactionId);
    for (final p in params) {
      w.u32(p);
    }
    return w.toBytes();
  }

  static OperationResponse decode(Uint8List payload) {
    if (payload.length < 6) {
      throw ProtocolFormatException('truncated OperationResponse');
    }
    final data = ByteData.sublistView(payload);
    int? dataPhase;
    var offset = 0;
    if (payload.length >= 10) {
      final lead = data.getUint32(0, Endian.little);
      if (lead <= 2 && (payload.length - 10) % 4 == 0) {
        dataPhase = lead;
        offset = 4;
      }
    }
    if ((payload.length - offset - 6) % 4 != 0) {
      throw ProtocolFormatException(
        'OperationResponse length ${payload.length} is not 6+4n or 10+4n',
      );
    }
    final code = data.getUint16(offset, Endian.little);
    final tid = data.getUint32(offset + 2, Endian.little);
    final params = <int>[];
    for (var i = offset + 6; i < payload.length; i += 4) {
      params.add(data.getUint32(i, Endian.little));
    }
    return OperationResponse(
      responseCode: code,
      transactionId: tid,
      dataPhase: dataPhase,
      params: params,
    );
  }
}

/// `Data` / `EndData` (types 10 / 12) payload prefix: `u32 transactionId + data`.
class DataPacket {
  const DataPacket({required this.transactionId, required this.data});

  final int transactionId;
  final Uint8List data;

  Uint8List encode() => (ByteWriter()
        ..u32(transactionId)
        ..bytes(data))
      .toBytes();

  static DataPacket decode(Uint8List payload) {
    final r = ByteReader(payload);
    final tid = r.u32('transaction id');
    final rest = r.bytes(r.remaining, 'data');
    return DataPacket(transactionId: tid, data: Uint8List.fromList(rest));
  }
}

/// `StartData` (packet type 9) payload.
class StartDataPacket {
  const StartDataPacket({
    required this.transactionId,
    required this.totalDataLength,
  });

  final int transactionId;
  final int totalDataLength;

  Uint8List encode() => (ByteWriter()
        ..u32(transactionId)
        ..u64(totalDataLength))
      .toBytes();

  static StartDataPacket decode(Uint8List payload) {
    final r = ByteReader(payload);
    final tid = r.u32('transaction id');
    final total = r.u64('total data length');
    r.expectEnd('StartData');
    return StartDataPacket(transactionId: tid, totalDataLength: total);
  }
}

/// Formats a GUID as lowercase hex without separators.
String guidToHex(List<int> guid) =>
    guid.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
