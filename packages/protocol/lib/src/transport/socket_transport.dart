import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'transport.dart';

/// [Transport] backed by a plain `dart:io` TCP socket.
///
/// Deliberately thin: framing, timeouts and retries live in the layers above.
class SocketTransport implements Transport {
  SocketTransport(
    this.host,
    this.port, {
    this.connectTimeout = const Duration(seconds: 5),
  });

  final String host;
  final int port;
  final Duration connectTimeout;

  Socket? _socket;
  StreamController<Uint8List>? _incoming;
  bool _closed = false;

  @override
  Future<void> connect() async {
    if (_socket != null || _closed) {
      throw StateError('SocketTransport.connect() called twice');
    }
    final socket = await Socket.connect(host, port, timeout: connectTimeout);
    socket.setOption(SocketOption.tcpNoDelay, true);
    _socket = socket;
    final controller = StreamController<Uint8List>();
    _incoming = controller;
    socket.listen(
      (chunk) {
        if (!controller.isClosed) {
          controller.add(Uint8List.fromList(chunk));
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!controller.isClosed) {
          controller.addError(error, stackTrace);
          controller.close();
        }
      },
      onDone: () {
        if (!controller.isClosed) controller.close();
      },
      cancelOnError: true,
    );
  }

  @override
  Future<void> send(Uint8List data) async {
    final socket = _socket;
    if (socket == null || _closed) {
      throw StateError('SocketTransport is not connected');
    }
    socket.add(data);
    await socket.flush();
  }

  @override
  Stream<Uint8List> get incoming {
    final controller = _incoming;
    if (controller == null) {
      throw StateError('SocketTransport.connect() has not completed');
    }
    return controller.stream;
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final socket = _socket;
    if (socket != null) {
      try {
        await socket.close();
      } catch (_) {
        // Closing a half-dead socket may throw; nothing useful to do here.
      }
      socket.destroy();
    }
    final controller = _incoming;
    if (controller != null && !controller.isClosed) {
      await controller.close();
    }
  }
}
