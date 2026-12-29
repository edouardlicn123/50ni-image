import 'dart:async';
import 'dart:collection';
import 'dart:math';
import 'dart:typed_data';

import '../packet/frame.dart';
import '../packet/packets.dart';
import '../transport/transport.dart';

/// Creates one fresh transport per channel (command / event) to the camera.
typedef TransportFactory = Transport Function();

/// A probe run that could not finish; [message] is user-presentable (zh).
class ProbeException implements Exception {
  ProbeException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Outcome of running [HandshakeProbe].
class ProbeReport {
  const ProbeReport({
    required this.ok,
    required this.logs,
    this.stage,
    this.cameraName,
    this.cameraGuidHex,
    this.connectionNumber,
  });

  /// True when the whole probe sequence (Init → event → OpenSession →
  /// SDIO_Connect ×3) succeeded.
  final bool ok;

  /// Ordered human-readable log lines (Chinese, shown in the UI and logcat).
  final List<String> logs;

  /// Last stage reached / failed at, e.g. `InitCommandRequest`.
  final String? stage;
  final String? cameraName;
  final String? cameraGuidHex;
  final int? connectionNumber;
}

/// Minimal live handshake probe (M1 milestone "探测屏"):
///
/// 1. command channel: `InitCommandRequest` → `InitCommandAck` / `InitFail`
/// 2. event channel: `InitEventRequest` → `InitEventAck`
/// 3. `OpenSession(1)`, then `SDIO_Connect` phases 1, 2, 3
///
/// It answers two open questions by experiment: whether this camera firmware
/// accepts an unknown random GUID, and whether the Sony init sequence works
/// as documented in `docs/spec/02-handshake-and-initialization.md`.
class HandshakeProbe {
  HandshakeProbe({
    required this.openCommand,
    required this.openEvent,
    Uint8List? guid,
    this.friendlyName = '50ni-image',
    this.timeout = const Duration(seconds: 5),
  }) : guid = guid ?? _randomGuid();

  final TransportFactory openCommand;
  final TransportFactory openEvent;
  final Uint8List guid;
  final String friendlyName;
  final Duration timeout;

  final List<String> _logs = <String>[];

  void _log(String line) => _logs.add(line);

  Future<ProbeReport> run() async {
    _logs.clear();
    _Channel? cmd;
    _Channel? evt;
    var stage = '连接命令通道';
    try {
      cmd = _Channel(openCommand(), 'cmd', timeout);
      await cmd.open();
      _log('已连接命令通道');

      stage = 'InitCommandRequest';
      final request = InitCommandRequest(guid: guid, friendlyName: friendlyName);
      _log('→ [cmd] InitCommandRequest guid=${guidToHex(guid)} '
          'name=$friendlyName ver=0x${ptpIpProtocolVersion.toRadixString(16)}');
      await cmd.send(PacketType.initCommandRequest, request.encode());

      final reply = await _expect(
        cmd,
        {PacketType.initCommandAck, PacketType.initFail},
        'InitCommandAck / InitFail',
      );
      if (reply.type == PacketType.initFail) {
        final fail = InitFail.decode(reply.payload);
        _log('← [cmd] InitFail reason=${fail.reason} '
            '(${initFailReasonName(fail.reason)})');
        return _report(
          ok: false,
          stage: 'InitFail',
        );
      }
      final ack = InitCommandAck.decode(reply.payload);
      _log('← [cmd] InitCommandAck conn=${ack.connectionNumber} '
          'camera="${ack.friendlyName}" '
          'ver=0x${ack.protocolVersion.toRadixString(16).padLeft(8, '0')} '
          'guid=${guidToHex(ack.guid)}');

      stage = '连接事件通道';
      evt = _Channel(openEvent(), 'evt', timeout);
      await evt.open();
      _log('已连接事件通道');

      stage = 'InitEventRequest';
      await evt.send(
        PacketType.initEventRequest,
        InitEventRequest(connectionNumber: ack.connectionNumber).encode(),
      );
      _log('→ [evt] InitEventRequest conn=${ack.connectionNumber}');
      await _expect(evt, {PacketType.initEventAck}, 'InitEventAck');
      _log('← [evt] InitEventAck');

      var tid = 1;
      stage = 'OpenSession';
      await _transact(
        cmd,
        tid: tid++,
        opCode: OperationCode.openSession,
        params: <int>[1],
        label: 'OpenSession(1)',
      );

      for (final phase in const <int>[1, 2]) {
        stage = 'SDIO_Connect $phase';
        await _transact(
          cmd,
          tid: tid++,
          opCode: SdioOperationCode.sdioConnect,
          params: <int>[phase, 0, 0],
          label: 'SDIO_Connect($phase,0,0)',
        );
      }

      stage = 'SDIO_GetExtDeviceInfo';
      await _transact(
        cmd,
        tid: tid++,
        opCode: SdioOperationCode.sdioGetExtDeviceInfo,
        params: <int>[300],
        label: 'SDIO_GetExtDeviceInfo(300)',
      );

      stage = 'SDIO_Connect 3';
      await _transact(
        cmd,
        tid: tid++,
        opCode: SdioOperationCode.sdioConnect,
        params: <int>[3, 0, 0],
        label: 'SDIO_Connect(3,0,0)',
      );

      _log('握手完成：Init 双通道 + OpenSession + SDIO_Connect 1/2 + '
          'GetExtDeviceInfo + SDIO_Connect 3 全部成功');
      return _report(
        ok: true,
        stage: 'done',
        ack: ack,
      );
    } on ProbeException catch (e) {
      _log('失败（$stage）：${e.message}');
      return _report(ok: false, stage: stage);
    } catch (e) {
      _log('失败（$stage）：$e');
      return _report(ok: false, stage: stage);
    } finally {
      await cmd?.close();
      await evt?.close();
    }
  }

  ProbeReport _report({required bool ok, required String stage, InitCommandAck? ack}) {
    return ProbeReport(
      ok: ok,
      logs: List<String>.unmodifiable(_logs),
      stage: stage,
      cameraName: ack?.friendlyName,
      cameraGuidHex: ack == null ? null : guidToHex(ack.guid),
      connectionNumber: ack?.connectionNumber,
    );
  }

  Future<OperationResponse> _transact(
    _Channel channel, {
    required int tid,
    required int opCode,
    required List<int> params,
    required String label,
  }) async {
    final request = OperationRequest(
      dataPhase: DataPhase.noDataOrDataIn,
      opCode: opCode,
      transactionId: tid,
      params: params,
    );
    await channel.send(PacketType.operationRequest, request.encode());
    _log('→ [cmd] OperationRequest $label '
        'op=0x${opCode.toRadixString(16)} tid=$tid params=$params');

    final deadline = DateTime.now().add(timeout);
    while (true) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw ProbeException('等待 $label 响应超时（${timeout.inMilliseconds}ms）');
      }
      final PtpIpFrame? frame;
      try {
        frame = await channel.next(remaining);
      } on TimeoutException {
        throw ProbeException('等待 $label 响应超时（${timeout.inMilliseconds}ms）');
      }
      if (frame == null) {
        throw ProbeException('$label 响应前连接已关闭');
      }
      switch (frame.type) {
        case PacketType.probeRequest:
          await channel.send(PacketType.probeResponse, Uint8List(0));
        case PacketType.operationResponse:
          final response = OperationResponse.decode(frame.payload);
          final code = response.responseCode;
          _log('← [cmd] OperationResponse $label '
              'code=0x${code.toRadixString(16).padLeft(4, '0')} '
              '(${responseCodeName(code)}) tid=${response.transactionId}'
              '${response.dataPhase != null ? ' dataPhase=${response.dataPhase}' : ''}'
              '${response.params.isEmpty ? '' : ' params=${response.params}'}');
          if (response.transactionId != tid) {
            throw ProbeException(
                '$label 响应 tid 不匹配：期望 $tid，实际 ${response.transactionId}');
          }
          if (code != ResponseCode.ok) {
            throw ProbeException('$label 被拒：${responseCodeName(code)}');
          }
          return response;
        case PacketType.startData:
          final start = StartDataPacket.decode(frame.payload);
          _log('← [cmd] StartData tid=${start.transactionId} '
              'total=${start.totalDataLength}B');
        case PacketType.data:
        case PacketType.endData:
          final data = DataPacket.decode(frame.payload);
          _log('← [cmd] ${packetTypeName(frame.type)} tid=${data.transactionId} '
              '${data.data.length}B');
        default:
          _log('← [cmd] ${packetTypeName(frame.type)} '
              '(${frame.payload.length}B) 忽略');
      }
    }
  }

  Future<PtpIpFrame> _expect(
    _Channel channel,
    Set<int> accepted,
    String what,
  ) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw ProbeException('等待 $what 超时（${timeout.inMilliseconds}ms）');
      }
      final PtpIpFrame? frame;
      try {
        frame = await channel.next(remaining);
      } on TimeoutException {
        throw ProbeException('等待 $what 超时（${timeout.inMilliseconds}ms）');
      }
      if (frame == null) {
        throw ProbeException('$what 到达前连接已关闭');
      }
      if (frame.type == PacketType.probeRequest) {
        await channel.send(PacketType.probeResponse, Uint8List(0));
        _log('← [${channel.name}] ProbeRequest，已回 ProbeResponse');
        continue;
      }
      if (accepted.contains(frame.type)) return frame;
      _log('← [${channel.name}] ${packetTypeName(frame.type)} '
          '(${frame.payload.length}B) 未预期，忽略');
    }
  }

  static Uint8List _randomGuid() {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
  }
}

class _Channel {
  _Channel(this.transport, this.name, this.timeout);

  final Transport transport;
  final String name;
  final Duration timeout;

  final PtpIpFrameDecoder _decoder = PtpIpFrameDecoder();
  final Queue<PtpIpFrame> _queue = Queue<PtpIpFrame>();
  StreamSubscription<Uint8List>? _subscription;
  Completer<void>? _waiter;
  Object? _error;
  bool _done = false;
  bool _opened = false;

  Future<void> open() async {
    await transport.connect();
    _opened = true;
    _subscription = transport.incoming.listen(
      (chunk) {
        try {
          _queue.addAll(_decoder.add(chunk));
        } catch (e) {
          _error = e;
        }
        _wake();
      },
      onError: (Object error) {
        _error = error;
        _wake();
      },
      onDone: () {
        _done = true;
        _wake();
      },
    );
  }

  Future<void> send(int type, Uint8List payload) async {
    await transport.send(encodeFrame(type, payload));
  }

  Future<PtpIpFrame?> next(Duration timeout) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      if (_queue.isNotEmpty) return _queue.removeFirst();
      if (_error != null) throw ProbeException('[$name] 读取失败：$_error');
      if (_done) return null;
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw TimeoutException('no frame within $timeout', timeout);
      }
      final waiter = Completer<void>();
      _waiter = waiter;
      try {
        await waiter.future.timeout(remaining);
      } on TimeoutException {
        if (identical(_waiter, waiter)) _waiter = null;
        if (_queue.isEmpty) {
          throw TimeoutException('no frame within $timeout', timeout);
        }
      }
    }
  }

  void _wake() {
    final waiter = _waiter;
    _waiter = null;
    if (waiter != null && !waiter.isCompleted) waiter.complete();
  }

  Future<void> close() async {
    if (!_opened) return;
    await _subscription?.cancel();
    await transport.close();
  }
}
