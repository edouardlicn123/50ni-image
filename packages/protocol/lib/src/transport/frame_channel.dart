import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import '../packet/frame.dart';
import 'transport.dart';

/// Framed byte channel on top of one [Transport].
///
/// Owns the frame decoder and a small queue so callers can await one frame at
/// a time with a deadline. When [autoAnswerProbe] is set, incoming
/// `ProbeRequest` frames are answered with `ProbeResponse` immediately and
/// never surface to the caller (keep-alive is a link-level concern).
class FrameChannel {
  FrameChannel(
    this.transport, {
    this.autoAnswerProbe = true,
    this.onProbeRequest,
  });

  final Transport transport;
  final bool autoAnswerProbe;

  /// Called after a `ProbeRequest` was answered (for logs / diagnostics).
  final void Function()? onProbeRequest;

  final PtpIpFrameDecoder _decoder = PtpIpFrameDecoder();
  final Queue<PtpIpFrame> _queue = Queue<PtpIpFrame>();
  StreamSubscription<Uint8List>? _subscription;
  Completer<void>? _waiter;
  Object? _error;
  bool _done = false;
  bool _opened = false;

  bool get isOpen => _opened && !_done;

  /// Connects the transport and starts reading frames.
  Future<void> open() async {
    if (_opened) throw StateError('FrameChannel.open() called twice');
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

  /// Encodes and sends one frame.
  Future<void> send(int type, Uint8List payload) async {
    if (!_opened) throw StateError('FrameChannel is not open');
    await transport.send(encodeFrame(type, payload));
  }

  /// Returns the next non-probe frame, waiting up to [timeout].
  ///
  /// Throws [TimeoutException] when no frame arrives in time, and returns
  /// `null` when the peer closed the connection. Throws [FrameChannelException]
  /// when the stream errored or the peer sent an undecodable frame.
  Future<PtpIpFrame?> next(Duration timeout) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      while (_queue.isNotEmpty) {
        final frame = _queue.removeFirst();
        if (autoAnswerProbe && frame.type == PacketType.probeRequest) {
          await send(PacketType.probeResponse, Uint8List(0));
          onProbeRequest?.call();
          continue;
        }
        return frame;
      }
      if (_error != null) throw FrameChannelException(_error!);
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
        if (_queue.isEmpty && _error == null && !_done) {
          throw TimeoutException('no frame within $timeout', timeout);
        }
      }
    }
  }

  /// Drops buffered frames (e.g. after a failed transaction).
  void discardBuffered() => _queue.clear();

  void _wake() {
    final waiter = _waiter;
    _waiter = null;
    if (waiter != null && !waiter.isCompleted) waiter.complete();
  }

  /// Cancels reading and closes the transport.
  Future<void> close() async {
    if (!_opened) return;
    _opened = false;
    _done = true;
    _wake();
    await _subscription?.cancel();
    await transport.close();
  }
}

/// Failure while reading frames (stream error or undecodable bytes).
class FrameChannelException implements Exception {
  FrameChannelException(this.cause);

  final Object cause;

  @override
  String toString() => 'FrameChannelException: $cause';
}
