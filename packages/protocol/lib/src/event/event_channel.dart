import 'dart:async';
import 'dart:typed_data';

import '../packet/frame.dart';
import '../packet/packets.dart';
import '../transport/frame_channel.dart';
import '../transport/transport.dart';

/// Event codes observed on the PTP/IP event channel
/// (see `docs/spec/06-events-and-controls.md` §1).
abstract final class EventCode {
  static const int storeAdded = 0x4004;
  static const int storeRemoved = 0x4005;
  static const int deviceInfoChanged = 0x4008;
  static const int captureComplete = 0x400D;
  static const int sdieObjectPropChanged = 0xC203;
  static const int sdieCaution = 0xC204;
  static const int sdieFocalMarkerInfoChanged = 0xC207;
  static const int sdieCameraSettingReadResult = 0xC209;
  static const int sdieFtpSettingReadResult = 0xC20A;
  static const int sdieContentsTransferEvent = 0xC20D;
  static const int sdieDisplayListChangedEvent = 0xC20F;
}

/// Human-readable name for an event code.
String eventCodeName(int code) => switch (code) {
      EventCode.storeAdded => 'StoreAdded',
      EventCode.storeRemoved => 'StoreRemoved',
      EventCode.deviceInfoChanged => 'DeviceInfoChanged',
      EventCode.captureComplete => 'CaptureComplete',
      EventCode.sdieObjectPropChanged => 'SDIE_ObjectPropChanged',
      EventCode.sdieCaution => 'SDIE_Caution',
      EventCode.sdieFocalMarkerInfoChanged => 'SDIE_FocalMarkerInfoChanged',
      EventCode.sdieCameraSettingReadResult => 'SDIE_CameraSettingReadResult',
      EventCode.sdieFtpSettingReadResult => 'SDIE_FTPSettingReadResult',
      EventCode.sdieContentsTransferEvent => 'SDIE_ContentsTransferEvent',
      EventCode.sdieDisplayListChangedEvent => 'SDIE_DisplayListChangedEvent',
      _ => 'Unknown(0x${code.toRadixString(16).padLeft(4, '0')})',
    };

/// One decoded `Event` (packet type 8) payload:
/// `u16 eventCode + u32 transactionId + u32[0..3] params`.
class CameraEvent {
  const CameraEvent({
    required this.code,
    required this.transactionId,
    this.params = const <int>[],
  });

  final int code;
  final int transactionId;
  final List<int> params;

  String get name => eventCodeName(code);

  /// Encodes the payload (without the 8-byte PTP/IP frame header).
  Uint8List encode() {
    if (params.length > 3) {
      throw ProtocolFormatException(
        'Event carries ${params.length} parameters (max 3)',
      );
    }
    final w = ByteWriter()
      ..u16(code)
      ..u32(transactionId);
    for (final p in params) {
      w.u32(p);
    }
    return w.toBytes();
  }

  static CameraEvent decode(Uint8List payload) {
    final r = ByteReader(payload);
    final code = r.u16('event code');
    final tid = r.u32('event transaction id');
    final params = <int>[];
    while (r.remaining >= 4) {
      params.add(r.u32('event parameter'));
    }
    r.expectEnd('Event');
    if (params.length > 3) {
      throw ProtocolFormatException(
        'Event carries ${params.length} parameters (max 3)',
      );
    }
    return CameraEvent(
      code: code,
      transactionId: tid,
      params: List<int>.unmodifiable(params),
    );
  }
}

/// Failure while opening or running the event channel.
class EventChannelException implements Exception {
  EventChannelException(this.message);

  final String message;

  @override
  String toString() => 'EventChannelException: $message';
}

/// Event-channel connection (second TCP link of a PTP/IP session).
///
/// [connect] performs `InitEventRequest` / `InitEventAck`, then pumps frames
/// in the background:
/// - `Event` frames are decoded into [CameraEvent]s and emitted on [events];
/// - `ProbeRequest` frames are answered with `ProbeResponse` automatically
///   (via the underlying [FrameChannel]).
///
/// The [events] stream is broadcast and closes when the peer disconnects or
/// [close] is called.
class EventChannel {
  EventChannel(
    this.transport, {
    this.onProbeRequest,
    this.onLog,
    this.timeout = const Duration(seconds: 5),
    this.idlePoll = const Duration(seconds: 30),
  });

  final Transport transport;

  /// Called after a `ProbeRequest` was answered.
  final void Function()? onProbeRequest;

  /// Diagnostic sink (one line per event/frame).
  final void Function(String line)? onLog;

  /// Deadline for `InitEventAck` (and other handshake frames).
  final Duration timeout;

  /// Longest wait between liveness checks in the frame pump.
  final Duration idlePoll;

  final StreamController<CameraEvent> _controller =
      StreamController<CameraEvent>.broadcast();
  final Completer<void> _closed = Completer<void>();

  FrameChannel? _channel;
  Future<void>? _pumpFuture;
  bool _opened = false;
  bool _closing = false;

  /// Decoded camera events, in arrival order.
  Stream<CameraEvent> get events => _controller.stream;

  /// Completes when the frame pump has stopped and [events] is done.
  Future<void> get closed => _closed.future;

  bool get isOpen => _opened && !_closing;

  /// Connects the event transport, sends `InitEventRequest` and waits for
  /// `InitEventAck`. After this completes, events are pumped asynchronously.
  Future<void> connect(int connectionNumber) async {
    if (_opened) throw StateError('EventChannel.connect() called twice');
    _opened = true;
    final channel = FrameChannel(
      transport,
      onProbeRequest: () {
        onLog?.call('← [evt] ProbeRequest，已回 ProbeResponse');
        onProbeRequest?.call();
      },
    );
    _channel = channel;
    try {
      await channel.open();
    } catch (e) {
      throw EventChannelException('无法连接事件通道：$e');
    }
    onLog?.call('已连接事件通道');

    await channel.send(
      PacketType.initEventRequest,
      InitEventRequest(connectionNumber: connectionNumber).encode(),
    );
    onLog?.call('→ [evt] InitEventRequest conn=$connectionNumber');

    final deadline = DateTime.now().add(timeout);
    while (true) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw EventChannelException(
          '等待 InitEventAck 超时（${timeout.inMilliseconds}ms）',
        );
      }
      final PtpIpFrame? frame;
      try {
        frame = await channel.next(remaining);
      } on TimeoutException {
        throw EventChannelException(
          '等待 InitEventAck 超时（${timeout.inMilliseconds}ms）',
        );
      } on FrameChannelException catch (e) {
        throw EventChannelException('事件通道读取失败：${e.cause}');
      }
      if (frame == null) {
        throw EventChannelException('InitEventAck 到达前连接已关闭');
      }
      if (frame.type == PacketType.initEventAck) {
        onLog?.call('← [evt] InitEventAck');
        break;
      }
      onLog?.call('← [evt] ${packetTypeName(frame.type)} '
          '(${frame.payload.length}B) 未预期，忽略');
    }
    _pumpFuture = _pump();
  }

  Future<void> _pump() async {
    try {
      while (!_closing) {
        final channel = _channel;
        if (channel == null) break;
        PtpIpFrame? frame;
        try {
          frame = await channel.next(idlePoll);
        } on TimeoutException {
          continue;
        } on FrameChannelException catch (e) {
          throw EventChannelException('事件通道读取失败：${e.cause}');
        }
        if (frame == null) break;
        if (frame.type == PacketType.event) {
          final event = CameraEvent.decode(frame.payload);
          onLog?.call('← [evt] Event ${event.name} '
              '(0x${event.code.toRadixString(16).padLeft(4, '0')}) '
              'tid=${event.transactionId}'
              '${event.params.isEmpty ? '' : ' params=${event.params}'}');
          if (!_controller.isClosed) _controller.add(event);
        } else {
          onLog?.call('← [evt] ${packetTypeName(frame.type)} '
              '(${frame.payload.length}B) 忽略');
        }
      }
    } catch (e) {
      onLog?.call('事件通道异常：$e');
      if (!_controller.isClosed) {
        _controller.addError(
          e is EventChannelException ? e : EventChannelException('$e'),
        );
      }
    } finally {
      if (!_controller.isClosed) await _controller.close();
      if (!_closed.isCompleted) _closed.complete();
    }
  }

  /// Stops pumping and closes both the transport and the [events] stream.
  Future<void> close() async {
    if (_closing) {
      await _closed.future;
      return;
    }
    _closing = true;
    final pump = _pumpFuture;
    await _channel?.close();
    if (pump != null) {
      try {
        await pump;
      } catch (_) {
        // Already surfaced through the stream / logs.
      }
    }
    if (!_controller.isClosed) await _controller.close();
    if (!_closed.isCompleted) _closed.complete();
  }
}
