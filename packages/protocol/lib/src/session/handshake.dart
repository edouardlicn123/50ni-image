import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import '../event/event_channel.dart';
import '../packet/frame.dart';
import '../packet/packets.dart';
import '../transaction/transaction_engine.dart';
import 'guid_store.dart';
import '../transport/transport.dart';

/// Creates one fresh transport per channel (command / event) to the camera.
typedef TransportFactory = Transport Function();

/// The camera rejected the handshake with `InitFail`.
///
/// On older firmware this means the initiator GUID is not paired
/// (see `docs/spec/02-handshake-and-initialization.md` §4).
class InitFailException implements Exception {
  InitFailException(this.reason);

  /// `0` rejected initiator, `1` busy, `2` unspecified.
  final int reason;

  String get reasonName => initFailReasonName(reason);

  @override
  String toString() => '相机拒绝握手：InitFail reason=$reason ($reasonName)';
}

/// The handshake failed at [stage] (connection, Init packets or event link).
class HandshakeException implements Exception {
  HandshakeException(this.stage, this.message, {this.cause});

  /// Stage label, e.g. `InitCommandRequest` or `连接事件通道`.
  final String stage;
  final String message;
  final Object? cause;

  @override
  String toString() => '$stage：$message';
}

/// Live handshake result: the two opened links plus the command ack.
class HandshakeResult {
  HandshakeResult({
    required this.ack,
    required this.command,
    required this.events,
  });

  final InitCommandAck ack;

  /// Command channel wrapped in a [TransactionEngine] (no transactions sent).
  final TransactionEngine command;

  /// Event channel after `InitEventRequest` / `InitEventAck`, pumping events.
  final EventChannel events;

  /// Closes both channels.
  Future<void> close() async {
    await events.close();
    await command.close();
  }
}

/// Generates a fresh random 16-byte initiator GUID.
Uint8List generateGuid() {
  final random = Random.secure();
  return Uint8List.fromList(List<int>.generate(16, (_) => random.nextInt(256)));
}

/// PTP/IP handshake (M1-3): opens the command link, sends
/// `InitCommandRequest` and awaits `InitCommandAck`, then opens the event link
/// and completes `InitEventRequest` / `InitEventAck`.
///
/// On success the caller owns the returned [HandshakeResult] and must close
/// it. On failure both links are closed before the exception propagates.
class Handshake {
  Handshake({
    required this.openCommand,
    required this.openEvent,
    Uint8List? guid,
    this.friendlyName = '50ni-image',
    this.timeout = const Duration(seconds: 5),
    this.onLog,
  }) : guid = guid ?? generateGuid();

  final TransportFactory openCommand;
  final TransportFactory openEvent;
  final Uint8List guid;
  final String friendlyName;
  final Duration timeout;
  final void Function(String line)? onLog;

  Future<HandshakeResult> run() async {
    TransactionEngine? cmd;
    EventChannel? evt;
    var stage = '连接命令通道';
    try {
      cmd = TransactionEngine(
        openCommand(),
        defaultTimeout: timeout,
        maxRetries: 0,
        onLog: onLog,
      );
      try {
        await cmd.open();
      } catch (e) {
        throw HandshakeException(stage, '$e', cause: e);
      }
      _log('已连接命令通道');

      stage = 'InitCommandRequest';
      final request =
          InitCommandRequest(guid: guid, friendlyName: friendlyName);
      _log('→ [cmd] InitCommandRequest guid=${maskGuid(guid)} '
          'name=$friendlyName ver=0x${ptpIpProtocolVersion.toRadixString(16)}');
      try {
        await cmd.sendFrame(
          PacketType.initCommandRequest,
          request.encode(),
        );
      } catch (e) {
        throw HandshakeException(stage, '$e', cause: e);
      }

      final reply = await _expectCommandFrame(
        cmd,
        {PacketType.initCommandAck, PacketType.initFail},
        'InitCommandAck / InitFail',
        stage,
      );
      if (reply.type == PacketType.initFail) {
        final fail = InitFail.decode(reply.payload);
        _log('← [cmd] InitFail reason=${fail.reason} '
            '(${initFailReasonName(fail.reason)})');
        throw InitFailException(fail.reason);
      }
      final ack = InitCommandAck.decode(reply.payload);
      _log('← [cmd] InitCommandAck conn=${ack.connectionNumber} '
          'camera="${ack.friendlyName}" '
          'ver=0x${ack.protocolVersion.toRadixString(16).padLeft(8, '0')} '
          'guid=${guidToHex(ack.guid)}');

      stage = '连接事件通道';
      evt = EventChannel(
        openEvent(),
        onLog: onLog,
        timeout: timeout,
      );
      try {
        await evt.connect(ack.connectionNumber);
      } on EventChannelException catch (e) {
        throw HandshakeException(stage, e.message, cause: e);
      }

      return HandshakeResult(
        ack: ack,
        command: cmd,
        events: evt,
      );
    } catch (e) {
      await evt?.close();
      await cmd?.close();
      if (e is InitFailException || e is HandshakeException) rethrow;
      throw HandshakeException(stage, '$e', cause: e);
    }
  }

  Future<PtpIpFrame> _expectCommandFrame(
    TransactionEngine engine,
    Set<int> accepted,
    String what,
    String stage,
  ) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw HandshakeException(
          stage,
          '等待 $what 超时（${timeout.inMilliseconds}ms）',
        );
      }
      final PtpIpFrame? frame;
      try {
        frame = await engine.nextFrame(remaining);
      } on TimeoutException {
        throw HandshakeException(
          stage,
          '等待 $what 超时（${timeout.inMilliseconds}ms）',
        );
      }
      if (frame == null) {
        throw HandshakeException(stage, '$what 到达前连接已关闭');
      }
      if (accepted.contains(frame.type)) return frame;
      _log('← [cmd] ${packetTypeName(frame.type)} '
          '(${frame.payload.length}B) 未预期，忽略');
    }
  }

  void _log(String line) {
    final sink = onLog;
    if (sink != null) sink(line);
  }
}
