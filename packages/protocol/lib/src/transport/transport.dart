import 'dart:typed_data';

/// Byte-stream transport to a PTP/IP peer (one TCP connection).
///
/// The transport moves raw bytes only: packet framing, transactions and
/// session state live above this interface. A real camera implements it with
/// `dart:io` sockets (`SocketTransport`, M1/M2); offline tests use
/// `ReplayTransport` from `protocol_replay`.
abstract interface class Transport {
  /// Opens the underlying connection.
  ///
  /// Must complete before [send] is called. Calling [connect] twice or after
  /// [close] is an error.
  Future<void> connect();

  /// Sends raw [data] to the peer.
  Future<void> send(Uint8List data);

  /// Bytes received from the peer, in arrival order.
  ///
  /// Chunk boundaries are arbitrary: one chunk may contain several PTP/IP
  /// packets or a fragment of one. The stream closes when [close] completes.
  Stream<Uint8List> get incoming;

  /// Closes the connection and completes the [incoming] stream.
  Future<void> close();
}
