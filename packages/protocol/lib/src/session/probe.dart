import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import '../packet/frame.dart';
import '../packet/packets.dart';
import '../transaction/transaction_engine.dart';
import '../transport/frame_channel.dart';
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
  /// SDIO_Connect 1/2 → GetExtDeviceInfo → SDIO_Connect 3) succeeded.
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
/// 3. transactions on [TransactionEngine]: `OpenSession(1)`,
///    `SDIO_Connect` phases 1 and 2, `SDIO_GetExtDeviceInfo(300)`,
///    `SDIO_Connect` phase 3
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
    TransactionEngine? cmd;
    FrameChannel? evt;
    var stage = '连接命令通道';
    try {
      cmd = TransactionEngine(
        openCommand(),
        defaultTimeout: timeout,
        maxRetries: 0,
        onLog: _log,
      );
      await cmd.open();
      _log('已连接命令通道');

      stage = 'InitCommandRequest';
      final request =
          InitCommandRequest(guid: guid, friendlyName: friendlyName);
      _log('→ [cmd] InitCommandRequest guid=${guidToHex(guid)} '
          'name=$friendlyName ver=0x${ptpIpProtocolVersion.toRadixString(16)}');
      await cmd.sendFrame(PacketType.initCommandRequest, request.encode());

      final reply = await _expectCommandFrame(
        cmd,
        {PacketType.initCommandAck, PacketType.initFail},
        'InitCommandAck / InitFail',
      );
      if (reply.type == PacketType.initFail) {
        final fail = InitFail.decode(reply.payload);
        _log('← [cmd] InitFail reason=${fail.reason} '
            '(${initFailReasonName(fail.reason)})');
        return _report(ok: false, stage: 'InitFail');
      }
      final ack = InitCommandAck.decode(reply.payload);
      _log('← [cmd] InitCommandAck conn=${ack.connectionNumber} '
          'camera="${ack.friendlyName}" '
          'ver=0x${ack.protocolVersion.toRadixString(16).padLeft(8, '0')} '
          'guid=${guidToHex(ack.guid)}');

      stage = '连接事件通道';
      evt = FrameChannel(
        openEvent(),
        onProbeRequest: () => _log('← [evt] ProbeRequest，已回 ProbeResponse'),
      );
      await evt.open();
      _log('已连接事件通道');

      stage = 'InitEventRequest';
      final eventRequest =
          InitEventRequest(connectionNumber: ack.connectionNumber).encode();
      _log('→ [evt] InitEventRequest conn=${ack.connectionNumber}');
      await evt.send(PacketType.initEventRequest, eventRequest);
      await _expectEventFrame(evt, {PacketType.initEventAck}, 'InitEventAck');
      _log('← [evt] InitEventAck');

      stage = 'OpenSession';
      await _runTransaction(
        cmd,
        label: 'OpenSession(1)',
        opCode: OperationCode.openSession,
        params: <int>[1],
      );

      for (final phase in const <int>[1, 2]) {
        stage = 'SDIO_Connect $phase';
        await _runTransaction(
          cmd,
          label: 'SDIO_Connect($phase,0,0)',
          opCode: SdioOperationCode.sdioConnect,
          params: <int>[phase, 0, 0],
        );
      }

      stage = 'SDIO_GetExtDeviceInfo';
      await _runTransaction(
        cmd,
        label: 'SDIO_GetExtDeviceInfo(300)',
        opCode: SdioOperationCode.sdioGetExtDeviceInfo,
        params: <int>[300],
      );

      stage = 'SDIO_Connect 3';
      await _runTransaction(
        cmd,
        label: 'SDIO_Connect(3,0,0)',
        opCode: SdioOperationCode.sdioConnect,
        params: <int>[3, 0, 0],
      );

      _log('握手完成：Init 双通道 + OpenSession + SDIO_Connect 1/2 + '
          'GetExtDeviceInfo + SDIO_Connect 3 全部成功');
      return _report(ok: true, stage: 'done', ack: ack);
    } on ProbeException catch (e) {
      _log('失败（$stage）：${e.message}');
      return _report(ok: false, stage: stage);
    } on TransactionException catch (e) {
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

  Future<TransactionResult> _runTransaction(
    TransactionEngine engine, {
    required String label,
    required int opCode,
    required List<int> params,
  }) async {
    final TransactionResult result;
    try {
      result = await engine.execute(
        opCode: opCode,
        params: params,
        label: label,
      );
    } on TransactionException catch (e) {
      if (e.kind == TransactionErrorKind.timeout) {
        throw ProbeException(e.message);
      }
      rethrow;
    }
    if (!result.isOk) {
      throw ProbeException('$label 被拒：${result.responseName}');
    }
    return result;
  }

  Future<PtpIpFrame> _expectCommandFrame(
    TransactionEngine engine,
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
        frame = await engine.nextFrame(remaining);
      } on TimeoutException {
        throw ProbeException('等待 $what 超时（${timeout.inMilliseconds}ms）');
      }
      if (frame == null) {
        throw ProbeException('$what 到达前连接已关闭');
      }
      if (accepted.contains(frame.type)) return frame;
      _log('← [cmd] ${packetTypeName(frame.type)} '
          '(${frame.payload.length}B) 未预期，忽略');
    }
  }

  Future<PtpIpFrame> _expectEventFrame(
    FrameChannel channel,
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
      if (accepted.contains(frame.type)) return frame;
      _log('← [evt] ${packetTypeName(frame.type)} '
          '(${frame.payload.length}B) 未预期，忽略');
    }
  }

  ProbeReport _report({
    required bool ok,
    required String stage,
    InitCommandAck? ack,
  }) {
    return ProbeReport(
      ok: ok,
      logs: List<String>.unmodifiable(_logs),
      stage: stage,
      cameraName: ack?.friendlyName,
      cameraGuidHex: ack == null ? null : guidToHex(ack.guid),
      connectionNumber: ack?.connectionNumber,
    );
  }

  static Uint8List _randomGuid() {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
  }
}
