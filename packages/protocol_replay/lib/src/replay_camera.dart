import 'dart:async';
import 'dart:typed_data';

import 'package:protocol/protocol.dart' show Transport;

import 'errors.dart';
import 'fixture.dart';
import 'wire.dart';

/// Scripted fake camera that answers a client from a recorded [Fixture].
///
/// Replay is deterministic and ignores fixture timestamps. Packets are matched
/// against the fixture in global `seq` order: whenever the client sends a
/// packet on a channel, the next recorded `c2s` packet must be for that
/// channel and match semantically (see `devdocs/design/02-replay-engine.md`).
/// After a match, every following `s2c` record up to the next `c2s` is emitted
/// on its channel, preserving wire bytes exactly.
class ReplayCamera {
  ReplayCamera(this.fixture) : _records = fixture.packets;

  final Fixture fixture;
  final List<FixturePacket> _records;
  final Map<String, _ChannelState> _channels = <String, _ChannelState>{};
  int _cursor = 0;

  /// Next fixture record index (0-based) that has not been consumed yet.
  int get cursor => _cursor;

  /// True once every fixture record has been delivered.
  bool get isExhausted => _cursor >= _records.length;

  /// Channel names present in the fixture, in first-seen order.
  List<String> get channels {
    final seen = <String>{};
    for (final packet in _records) {
      seen.add(packet.conn);
    }
    return List<String>.unmodifiable(seen);
  }

  /// Opens the client side of [channel] (a fresh [Transport]).
  ///
  /// Each channel can be opened once; extra connections use suffixed names
  /// such as `cmd-2` in the fixture.
  Transport open(String channel) {
    if (!_records.any((packet) => packet.conn == channel)) {
      throw ArgumentError.value(
        channel,
        'channel',
        'channel is not present in fixture "${fixture.header.name}"',
      );
    }
    final state = _channels.putIfAbsent(channel, () => _ChannelState(channel));
    if (state.claimed) {
      throw StateError('Replay channel "$channel" is already open');
    }
    state.claimed = true;
    return ReplayTransport._(this, state);
  }

  /// Closes every channel stream opened so far.
  Future<void> dispose() async {
    for (final state in _channels.values) {
      if (!state.closed) {
        state.closed = true;
        // A single-subscription controller never completes close() if nobody
        // ever listened; don't make callers wait on that.
        unawaited(state.controller.close());
      }
    }
  }

  void _onFrame(_ChannelState channel, PtpIpFrame frame) {
    if (channel.closed) {
      throw ReplayException('channel "${channel.name}" is closed');
    }
    _flushServerPackets();
    if (_cursor >= _records.length) {
      throw ReplayMismatchException(
        'replay script exhausted; unexpected ${_describeFrame(frame)} '
        'on channel "${channel.name}"',
      );
    }
    final expected = _records[_cursor];
    if (expected.dir != 'c2s') {
      throw ReplayException(
        'fixture is malformed at packet #${expected.seq}: expected c2s',
      );
    }
    if (expected.conn != channel.name) {
      throw ReplayMismatchException(
        'expected client packet #${expected.seq} '
        '(${ptpIpTypeName(expected.type)}) on channel "${expected.conn}", '
        'got ${_describeFrame(frame)} on channel "${channel.name}"',
      );
    }
    final mismatch = _matchMismatch(expected, frame);
    if (mismatch != null) {
      throw ReplayMismatchException(
        'client packet #${expected.seq} (${ptpIpTypeName(expected.type)}) '
        'mismatch: $mismatch',
      );
    }
    _cursor++;
    _flushServerPackets();
  }

  void _flushServerPackets() {
    while (_cursor < _records.length && _records[_cursor].dir == 's2c') {
      final packet = _records[_cursor];
      final bytes = packet.toWireBytes();
      final state = _channels.putIfAbsent(
        packet.conn,
        () => _ChannelState(packet.conn),
      );
      if (state.closed) {
        throw ReplayException(
          'cannot deliver fixture packet #${packet.seq}: '
          'channel "${packet.conn}" is closed',
        );
      }
      state.controller.add(bytes);
      _cursor++;
    }
  }
}

/// Client-side [Transport] backed by a [ReplayCamera] channel.
class ReplayTransport implements Transport {
  ReplayTransport._(this._camera, this._state);

  final ReplayCamera _camera;
  final _ChannelState _state;

  @override
  Future<void> connect() async {
    if (_state.closed) {
      throw StateError('Replay channel "${_state.name}" is closed');
    }
    if (_state.connected) {
      throw StateError('Replay channel "${_state.name}" is already connected');
    }
    _state.connected = true;
  }

  @override
  Future<void> send(Uint8List data) async {
    if (!_state.connected) {
      throw StateError('Replay channel "${_state.name}" is not connected');
    }
    if (_state.closed) {
      throw StateError('Replay channel "${_state.name}" is closed');
    }
    final frames = _state.decoder.add(data);
    for (final frame in frames) {
      _camera._onFrame(_state, frame);
    }
  }

  @override
  Stream<Uint8List> get incoming => _state.controller.stream;

  @override
  Future<void> close() async {
    if (_state.closed) {
      return;
    }
    _state.closed = true;
    // See ReplayCamera.dispose(): never await close() on a controller that
    // might not have a listener.
    unawaited(_state.controller.close());
  }
}

class _ChannelState {
  _ChannelState(this.name);

  final String name;
  final StreamController<Uint8List> controller = StreamController<Uint8List>();
  final PtpIpFrameDecoder decoder = PtpIpFrameDecoder();
  bool claimed = false;
  bool connected = false;
  bool closed = false;
}

String? _matchMismatch(FixturePacket expected, PtpIpFrame actual) {
  if (expected.type != actual.type) {
    return 'expected type ${expected.type} (${ptpIpTypeName(expected.type)}), '
        'got type ${actual.type} (${ptpIpTypeName(actual.type)})';
  }
  switch (expected.type) {
    case 3:
      // InitEventRequest: u32 connectionNumber (the client must echo the
      // connection number assigned by InitCommandAck).
      if (actual.payload.length != 4) {
        return 'InitEventRequest payload must be 4 bytes, '
            'got ${actual.payload.length}';
      }
      if (expected.payload.length >= 4) {
        final expectedConn = readUint32Le(expected.payload, 0);
        final actualConn = readUint32Le(actual.payload, 0);
        if (expectedConn != actualConn) {
          return 'connectionNumber expected $expectedConn, got $actualConn';
        }
      }
      return null;
    case 6:
      // OperationRequest: u32 dataPhase, u16 opCode, u32 tid, u32 params[].
      final expectedOp = _OperationRequest.tryParse(expected.payload);
      final actualOp = _OperationRequest.tryParse(actual.payload);
      if (expectedOp == null) {
        return 'fixture OperationRequest #${expected.seq} is malformed';
      }
      if (actualOp == null) {
        return 'OperationRequest payload is malformed '
            '(${actual.payload.length} bytes)';
      }
      if (expectedOp.phase != actualOp.phase) {
        return 'dataPhase expected ${expectedOp.phase}, got ${actualOp.phase}';
      }
      if (expectedOp.op != actualOp.op) {
        return 'opCode expected ${_hex4(expectedOp.op)} '
            '(${expected.opName ?? 'unknown'}), '
            'got ${_hex4(actualOp.op)}';
      }
      if (expectedOp.tid != actualOp.tid) {
        return 'transactionId expected ${expectedOp.tid}, got ${actualOp.tid}';
      }
      if (!_listEquals(expectedOp.params, actualOp.params)) {
        return 'params expected ${expectedOp.params}, got ${actualOp.params}';
      }
      return null;
    case 1:
      // InitCommandRequest carries a client-chosen GUID and friendly name;
      // only the packet type has to match the fixture.
      return null;
    default:
      if (!_bytesEqual(expected.payload, actual.payload)) {
        return 'payload does not match fixture packet #${expected.seq}';
      }
      return null;
  }
}

class _OperationRequest {
  const _OperationRequest(this.phase, this.op, this.tid, this.params);

  final int phase;
  final int op;
  final int tid;
  final List<int> params;

  static _OperationRequest? tryParse(Uint8List payload) {
    if (payload.length < 10) {
      return null;
    }
    final data = ByteData.sublistView(payload);
    final phase = data.getUint32(0, Endian.little);
    final op = data.getUint16(4, Endian.little);
    final tid = data.getUint32(6, Endian.little);
    final rest = payload.length - 10;
    if (rest % 4 != 0) {
      return null;
    }
    final params = <int>[];
    for (var offset = 0; offset < rest; offset += 4) {
      params.add(data.getUint32(10 + offset, Endian.little));
    }
    return _OperationRequest(phase, op, tid, params);
  }
}

bool _bytesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}

bool _listEquals(List<int> a, List<int> b) {
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}

String _hex4(int value) =>
    '0x${value.toRadixString(16).toUpperCase().padLeft(4, '0')}';

String _describeFrame(PtpIpFrame frame) =>
    '${ptpIpTypeName(frame.type)} (type ${frame.type}, '
    '${frame.payload.length} byte payload)';
