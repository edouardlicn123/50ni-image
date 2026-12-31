import 'dart:async';
import 'dart:typed_data';

import '../packet/frame.dart';
import '../packet/packets.dart';
import '../transport/frame_channel.dart';
import '../transport/transport.dart';

/// Classification of [TransactionException].
enum TransactionErrorKind {
  /// The peer did not finish the transaction within its deadline.
  timeout,

  /// The connection closed before the response arrived.
  connectionClosed,

  /// The transport or frame stream failed.
  transport,

  /// The camera answered with protocol data that violates the spec
  /// (wrong transaction id, inconsistent DataIn length, undecodable payload).
  protocol,
}

/// A transaction that did not produce a valid [TransactionResult].
///
/// A well-formed camera rejection (non-`OK` response code) is *not* an
/// exception: it comes back as a normal [TransactionResult] with [isOk] false.
class TransactionException implements Exception {
  TransactionException(
    this.kind,
    this.message, {
    this.code,
    this.cause,
  });

  final TransactionErrorKind kind;
  final String message;

  /// PTP response code to surface for this failure.
  ///
  /// Timeouts map to `0x2017 DeviceBusy` (see `docs/spec/03` §3); protocol
  /// violations carry `0x2004 InvalidTransactionID` or
  /// `0x2007 IncompleteTransfer` as applicable.
  final int? code;

  final Object? cause;

  @override
  String toString() => 'TransactionException(${kind.name}'
      '${code == null ? '' : ', 0x${code!.toRadixString(16)}'}): $message';
}

/// Final outcome of one completed PTP/IP transaction.
class TransactionResult {
  const TransactionResult({
    required this.transactionId,
    required this.responseCode,
    required this.params,
    required this.data,
    this.declaredDataLength,
  });

  final int transactionId;
  final int responseCode;
  final List<int> params;

  /// Accumulated DataIn payload (`Data` + `EndData` chunks); empty if none.
  final Uint8List data;

  /// `totalDataLength` from `StartData`, when the camera sent one.
  final int? declaredDataLength;

  bool get isOk => responseCode == ResponseCode.ok;

  String get responseName => responseCodeName(responseCode);
}

/// PTP/IP transaction layer on one command-channel transport.
///
/// Responsibilities (M1-2, see `docs/spec/03-transactions-and-events.md`):
/// - assign monotonic `TransactionID`s starting at 1 (first request of a
///   session is `tid=1`, as observed on A7C);
/// - serialize transactions (the camera handles one in-flight request);
/// - run the NoData / DataIn / DataOut phases and reassemble `DataIn`;
/// - enforce per-transaction deadlines and validate `tid` and length;
/// - optionally retry *idempotent* requests on timeout;
/// - auto-answer `ProbeRequest` frames on the command channel.
///
/// Session-level policy (closing the session when a non-handshake transaction
/// times out) belongs to the session layer above; this engine only reports
/// [TransactionErrorKind.timeout] with code `0x2017`.
class TransactionEngine {
  TransactionEngine(
    this.transport, {
    this.defaultTimeout = const Duration(seconds: 30),
    this.maxRetries = 0,
    this.retryDelay = const Duration(milliseconds: 200),
    this.onLog,
  });

  final Transport transport;

  /// Deadline for one attempt when [execute] does not override it.
  final Duration defaultTimeout;

  /// Default retry count for calls with `idempotent: true`.
  final int maxRetries;

  /// Delay between retry attempts.
  final Duration retryDelay;

  /// Optional diagnostic sink (one line per event).
  final void Function(String line)? onLog;

  FrameChannel? _channel;
  int _nextTid = 1;
  Future<void> _queue = Future<void>.value();
  bool _closed = false;

  /// True after [open] completed and before [close].
  bool get isOpen => _channel != null && !_closed;

  /// Next transaction id that will be used (exposed for diagnostics/tests).
  int get nextTransactionId => _nextTid;

  /// Connects the command channel and starts reading frames.
  Future<void> open() async {
    if (_channel != null) throw StateError('TransactionEngine.open() twice');
    final channel = FrameChannel(
      transport,
      onProbeRequest: () => _log('← [cmd] ProbeRequest，已回 ProbeResponse'),
    );
    await channel.open();
    _channel = channel;
  }

  /// Sends a raw frame on the command channel (handshake packets that are
  /// not transactions, e.g. `InitCommandRequest`).
  ///
  /// Must not be called while [execute] is running.
  Future<void> sendFrame(int type, Uint8List payload) =>
      _requireChannel().send(type, payload);

  /// Reads the next non-probe frame from the command channel.
  ///
  /// Returns `null` when the connection closed; throws [TimeoutException] on
  /// deadline expiry. Must not be called while [execute] is running.
  Future<PtpIpFrame?> nextFrame(Duration timeout) =>
      _requireChannel().next(timeout);

  /// Executes one transaction.
  ///
  /// [dataOut] switches the request to the DataOut phase (overrides
  /// [dataPhase] to [DataPhase.dataOut]) and is sent as one `StartData` +
  /// one `EndData`, matching the official app's observed behaviour.
  ///
  /// Set [idempotent] only for read-style operations: timeouts are retried up
  /// to [retries] times (falling back to [maxRetries]) with a fresh `tid`.
  Future<TransactionResult> execute({
    required int opCode,
    List<int> params = const <int>[],
    int? dataPhase,
    Uint8List? dataOut,
    bool idempotent = false,
    Duration? timeout,
    int? retries,
    String? label,
    void Function(int received, int? total)? onDataProgress,
  }) {
    final completer = Completer<TransactionResult>();
    final previous = _queue;
    final gate = Completer<void>();
    _queue = gate.future;
    previous.then((_) async {
      try {
        final result = await _runTransaction(
          opCode: opCode,
          params: params,
          dataPhase: dataPhase ??
              (dataOut != null ? DataPhase.dataOut : DataPhase.noDataOrDataIn),
          dataOut: dataOut,
          idempotent: idempotent,
          timeout: timeout ?? defaultTimeout,
          retries: retries,
          label: label,
          onDataProgress: onDataProgress,
        );
        completer.complete(result);
      } catch (e, st) {
        completer.completeError(e, st);
      } finally {
        if (!gate.isCompleted) gate.complete();
      }
    });
    return completer.future;
  }

  Future<TransactionResult> _runTransaction({
    required int opCode,
    required List<int> params,
    required int dataPhase,
    required Uint8List? dataOut,
    required bool idempotent,
    required Duration timeout,
    required int? retries,
    required String? label,
    required void Function(int received, int? total)? onDataProgress,
  }) async {
    final channel = _requireChannel();
    final allowedRetries = idempotent ? (retries ?? maxRetries) : 0;
    final name = label ?? 'op=0x${opCode.toRadixString(16)}';

    for (var attempt = 0;; attempt++) {
      final tid = _allocateTid();
      _log('→ [cmd] OperationRequest $name op=0x${opCode.toRadixString(16)} '
          'tid=$tid params=$params');
      try {
        await channel.send(
          PacketType.operationRequest,
          OperationRequest(
            dataPhase: dataPhase,
            opCode: opCode,
            transactionId: tid,
            params: params,
          ).encode(),
        );
        if (dataOut != null) {
          await channel.send(
            PacketType.startData,
            StartDataPacket(
              transactionId: tid,
              totalDataLength: dataOut.length,
            ).encode(),
          );
          _log('→ [cmd] StartData tid=$tid total=${dataOut.length}B');
          await channel.send(
            PacketType.endData,
            DataPacket(transactionId: tid, data: dataOut).encode(),
          );
          _log('→ [cmd] EndData tid=$tid ${dataOut.length}B');
        }
        return await _collect(
          channel,
          tid: tid,
          label: name,
          timeout: timeout,
          onDataProgress: onDataProgress,
        );
      } on TransactionException catch (e) {
        if (e.kind == TransactionErrorKind.timeout &&
            attempt < allowedRetries) {
          _log('$name 超时，重试 ${attempt + 1}/$allowedRetries');
          await Future<void>.delayed(retryDelay);
          continue;
        }
        rethrow;
      }
    }
  }

  Future<TransactionResult> _collect(
    FrameChannel channel, {
    required int tid,
    required String label,
    required Duration timeout,
    required void Function(int received, int? total)? onDataProgress,
  }) async {
    final deadline = DateTime.now().add(timeout);
    final data = BytesBuilder(copy: false);
    int? declaredTotal;
    while (true) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw _timeout(label, timeout);
      }
      final PtpIpFrame? frame;
      try {
        frame = await channel.next(remaining);
      } on TimeoutException {
        throw _timeout(label, timeout);
      } on FrameChannelException catch (e) {
        throw TransactionException(
          TransactionErrorKind.transport,
          '$label 读取失败：${e.cause}',
          cause: e.cause,
        );
      }
      if (frame == null) {
        throw TransactionException(
          TransactionErrorKind.connectionClosed,
          '$label 响应前连接已关闭',
        );
      }
      try {
        switch (frame.type) {
          case PacketType.operationResponse:
            final response = OperationResponse.decode(frame.payload);
            _log('← [cmd] OperationResponse $label '
                'code=0x${response.responseCode.toRadixString(16).padLeft(4, '0')} '
                '(${responseCodeName(response.responseCode)}) '
                'tid=${response.transactionId}'
                '${response.params.isEmpty ? '' : ' params=${response.params}'}');
            if (response.transactionId != tid) {
              // A response from an earlier timed-out transaction can arrive
              // late on the single command channel. Skipping old tids prevents
              // one timeout from cascading into permanent tid desync for every
              // subsequent transaction (including shutter controls).
              if (response.transactionId > 0 && response.transactionId < tid) {
                _log('← [cmd] 忽略迟到的旧事务响应 $label '
                    'tid=${response.transactionId}（当前 $tid）');
                continue;
              }
              throw TransactionException(
                TransactionErrorKind.protocol,
                '$label 响应 tid 不匹配：期望 $tid，实际 ${response.transactionId}',
                code: 0x2004,
              );
            }
            final bytes = data.takeBytes();
            if (declaredTotal != null && bytes.length != declaredTotal) {
              throw TransactionException(
                TransactionErrorKind.protocol,
                '$label DataIn 长度不一致：声明 $declaredTotal，实际 ${bytes.length}',
                code: 0x2007,
              );
            }
            return TransactionResult(
              transactionId: tid,
              responseCode: response.responseCode,
              params: response.params,
              data: bytes,
              declaredDataLength: declaredTotal,
            );
          case PacketType.startData:
            final start = StartDataPacket.decode(frame.payload);
            _log('← [cmd] StartData tid=${start.transactionId} '
                'total=${start.totalDataLength}B');
            if (start.transactionId != tid) {
              if (start.transactionId > 0 && start.transactionId < tid) {
                _log('← [cmd] 忽略迟到的旧事务 StartData '
                    'tid=${start.transactionId}（当前 $tid）');
                continue;
              }
              throw _wrongTid(label, tid, start.transactionId);
            }
            declaredTotal = start.totalDataLength;
          case PacketType.data:
          case PacketType.endData:
            final chunk = DataPacket.decode(frame.payload);
            _log('← [cmd] ${packetTypeName(frame.type)} '
                'tid=${chunk.transactionId} ${chunk.data.length}B');
            if (chunk.transactionId != tid) {
              if (chunk.transactionId > 0 && chunk.transactionId < tid) {
                _log('← [cmd] 忽略迟到的旧事务数据帧 '
                    'tid=${chunk.transactionId}（当前 $tid）');
                continue;
              }
              throw _wrongTid(label, tid, chunk.transactionId);
            }
            data.add(chunk.data);
            onDataProgress?.call(
              data.length,
              declaredTotal,
            );
          default:
            _log('← [cmd] ${packetTypeName(frame.type)} '
                '(${frame.payload.length}B) 忽略');
        }
      } on ProtocolFormatException catch (e) {
        throw TransactionException(
          TransactionErrorKind.protocol,
          '$label 响应无法解析：${e.message}',
          cause: e,
        );
      }
    }
  }

  TransactionException _timeout(String label, Duration timeout) {
    return TransactionException(
      TransactionErrorKind.timeout,
      '等待 $label 响应超时（${timeout.inMilliseconds}ms）',
      code: 0x2017,
    );
  }

  TransactionException _wrongTid(String label, int expected, int actual) {
    return TransactionException(
      TransactionErrorKind.protocol,
      '$label 响应 tid 不匹配：期望 $expected，实际 $actual',
      code: 0x2004,
    );
  }

  int _allocateTid() {
    final tid = _nextTid;
    _nextTid = _nextTid >= 0xFFFFFFFF ? 1 : _nextTid + 1;
    return tid;
  }

  FrameChannel _requireChannel() {
    final channel = _channel;
    if (channel == null || _closed) {
      throw StateError('TransactionEngine is not open');
    }
    return channel;
  }

  void _log(String line) {
    final sink = onLog;
    if (sink != null) sink(line);
  }

  /// Stops reading and closes the transport.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final channel = _channel;
    _channel = null;
    await channel?.close();
  }
}
