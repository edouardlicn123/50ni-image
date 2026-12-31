import 'dart:async';
import 'dart:typed_data';

import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

void main() {
  group('TransactionEngine', () {
    test('assigns monotonic tids from 1 and returns OK results', () async {
      final camera = _FakeCamera(onRequest: (req, cam) => cam.respond(req));
      final engine = await _open(camera);

      final first = await engine.execute(opCode: 0x1002, params: [1]);
      final second = await engine.execute(opCode: 0x1003);

      expect(first.isOk, isTrue);
      expect(first.transactionId, 1);
      expect(first.responseCode, 0x2001);
      expect(second.transactionId, 2);
      expect(camera.tids, <int>[1, 2]);
      expect(camera.requests.map((r) => r.opCode), <int>[0x1002, 0x1003]);
      expect(camera.requests.first.params, <int>[1]);
      expect(engine.nextTransactionId, 3);
    });

    test('collects DataIn chunks and reports progress', () async {
      final camera = _FakeCamera(onRequest: (req, cam) {
        cam.send(
            PacketType.startData,
            StartDataPacket(
                    transactionId: req.transactionId, totalDataLength: 10)
                .encode());
        cam.send(
            PacketType.data,
            DataPacket(
                transactionId: req.transactionId,
                data: Uint8List.fromList(<int>[1, 2, 3, 4])).encode());
        cam.send(
            PacketType.data,
            DataPacket(
                transactionId: req.transactionId,
                data: Uint8List.fromList(<int>[5, 6, 7, 8])).encode());
        cam.send(
            PacketType.endData,
            DataPacket(
                transactionId: req.transactionId,
                data: Uint8List.fromList(<int>[9, 10])).encode());
        cam.respond(req);
      });
      final engine = await _open(camera);
      final progress = <String>[];

      final result = await engine.execute(
        opCode: 0x9202,
        params: [300],
        onDataProgress: (received, total) => progress.add('$received/$total'),
      );

      expect(result.isOk, isTrue);
      expect(result.data, List<int>.generate(10, (i) => i + 1));
      expect(result.declaredDataLength, 10);
      expect(progress, <String>['4/10', '8/10', '10/10']);
    });

    test('returns non-OK response codes as normal results', () async {
      final camera = _FakeCamera(
        onRequest: (req, cam) => cam.respond(req, code: 0x2005),
      );
      final engine = await _open(camera);

      final result = await engine.execute(opCode: 0x9999);

      expect(result.isOk, isFalse);
      expect(result.responseCode, 0x2005);
      expect(result.responseName, 'OperationNotSupported');
    });

    test('sends DataOut as one StartData + one EndData', () async {
      final camera = _FakeCamera(onRequest: (req, cam) => cam.respond(req));
      final engine = await _open(camera);

      final result = await engine.execute(
        opCode: 0x9207,
        dataOut: Uint8List.fromList(<int>[9, 8, 7]),
      );

      expect(result.isOk, isTrue);
      expect(camera.requests.single.dataPhase, DataPhase.dataOut);
      expect(camera.startDataPackets.single.transactionId, 1);
      expect(camera.startDataPackets.single.totalDataLength, 3);
      expect(camera.endDataPackets.single.transactionId, 1);
      expect(camera.endDataPackets.single.data, <int>[9, 8, 7]);
      expect(camera.events,
          <String>['req:1', 'startData:1', 'endData:1', 'resp:1']);
    });

    test('serializes concurrent transactions and keeps results paired',
        () async {
      final camera = _FakeCamera(onRequest: (req, cam) async {
        await Future<void>.delayed(
            Duration(milliseconds: req.transactionId == 1 ? 80 : 10));
        cam.respond(req);
      });
      final engine = await _open(camera);

      final first = engine.execute(opCode: 0x1002, label: 'first');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final second = engine.execute(opCode: 0x1003, label: 'second');
      final results =
          await Future.wait(<Future<TransactionResult>>[first, second]);

      expect(results[0].transactionId, 1);
      expect(results[1].transactionId, 2);
      // The second request must not reach the camera before the first reply.
      expect(camera.events, <String>['req:1', 'resp:1', 'req:2', 'resp:2']);
    });

    test('retries an idempotent transaction after timeout with a new tid',
        () async {
      final camera = _FakeCamera(onRequest: (req, cam) {
        if (req.transactionId == 1) return; // drop first attempt
        cam.respond(req);
      });
      final logs = <String>[];
      final engine = await _open(
        camera,
        timeout: const Duration(milliseconds: 60),
        maxRetries: 1,
        retryDelay: const Duration(milliseconds: 5),
        logs: logs,
      );

      final result = await engine.execute(opCode: 0x1001, idempotent: true);

      expect(result.isOk, isTrue);
      expect(result.transactionId, 2);
      expect(camera.tids, <int>[1, 2]);
      expect(logs.join('\n'), contains('重试 1/1'));
    });

    test('does not retry non-idempotent transactions', () async {
      final camera = _FakeCamera(onRequest: (req, cam) {
        // Never answer.
      });
      final engine = await _open(
        camera,
        timeout: const Duration(milliseconds: 60),
        maxRetries: 2,
        retryDelay: const Duration(milliseconds: 5),
      );

      await expectLater(
        engine.execute(opCode: 0x9207, dataOut: Uint8List.fromList(<int>[1])),
        throwsA(isA<TransactionException>()
            .having((e) => e.kind, 'kind', TransactionErrorKind.timeout)
            .having((e) => e.code, 'code', 0x2017)),
      );
      expect(camera.tids, <int>[1]);
    });

    test('times out with code 0x2017 and accepts the next transaction',
        () async {
      final camera = _FakeCamera(onRequest: (req, cam) {
        if (req.transactionId == 1) return;
        cam.respond(req);
      });
      final engine = await _open(
        camera,
        timeout: const Duration(milliseconds: 60),
      );

      await expectLater(
        engine.execute(opCode: 0x1002, label: 'OpenSession(1)'),
        throwsA(isA<TransactionException>()
            .having((e) => e.kind, 'kind', TransactionErrorKind.timeout)
            .having((e) => e.code, 'code', 0x2017)
            .having((e) => e.message, 'message', contains('OpenSession(1)'))),
      );

      final next = await engine.execute(opCode: 0x1003);
      expect(next.isOk, isTrue);
      expect(next.transactionId, 2);
    });

    test('ignores late frames from an earlier timed-out transaction', () async {
      final camera = _FakeCamera(onRequest: (req, cam) {
        if (req.transactionId == 2) {
          // A timed-out tid=1 transaction finally answers during tid=2.
          cam.send(
            PacketType.startData,
            StartDataPacket(transactionId: 1, totalDataLength: 3).encode(),
          );
          cam.send(
            PacketType.data,
            DataPacket(
                    transactionId: 1, data: Uint8List.fromList(<int>[9, 9, 9]))
                .encode(),
          );
          cam.send(
            PacketType.operationResponse,
            OperationResponse(
                    responseCode: 0x2001, transactionId: 1)
                .encode(includeDataPhase: false),
          );
        }
        cam.respond(req);
      });
      final logs = <String>[];
      final engine = await _open(camera, logs: logs);

      expect((await engine.execute(opCode: 0x1002)).transactionId, 1);
      final second = await engine.execute(opCode: 0x1009);

      expect(second.isOk, isTrue);
      expect(second.transactionId, 2);
      expect(second.data, isEmpty);
      expect(second.declaredDataLength, isNull);
      expect(logs.any((l) => l.contains('忽略迟到的旧事务响应')), isTrue);
      expect(logs.any((l) => l.contains('忽略迟到的旧事务数据帧')), isTrue);
    });

    test('rejects a response with a mismatched tid', () async {
      final camera = _FakeCamera(
        onRequest: (req, cam) => cam.respond(req, tid: req.transactionId + 9),
      );
      final engine = await _open(camera);

      await expectLater(
        engine.execute(opCode: 0x1002),
        throwsA(isA<TransactionException>()
            .having((e) => e.kind, 'kind', TransactionErrorKind.protocol)
            .having((e) => e.code, 'code', 0x2004)),
      );
    });

    test('rejects DataIn shorter than the declared StartData length', () async {
      final camera = _FakeCamera(onRequest: (req, cam) {
        cam.send(
            PacketType.startData,
            StartDataPacket(
                    transactionId: req.transactionId, totalDataLength: 10)
                .encode());
        cam.send(
            PacketType.data,
            DataPacket(
                transactionId: req.transactionId,
                data: Uint8List.fromList(<int>[1, 2, 3, 4])).encode());
        cam.respond(req);
      });
      final engine = await _open(camera);

      await expectLater(
        engine.execute(opCode: 0x9202),
        throwsA(isA<TransactionException>()
            .having((e) => e.kind, 'kind', TransactionErrorKind.protocol)
            .having((e) => e.code, 'code', 0x2007)),
      );
    });

    test('answers ProbeRequest received during a transaction', () async {
      final camera = _FakeCamera(onRequest: (req, cam) {
        cam.send(PacketType.probeRequest, const <int>[]);
        cam.respond(req);
      });
      final engine = await _open(camera);

      final result = await engine.execute(opCode: 0x1002);

      expect(result.isOk, isTrue);
      expect(camera.probeResponses, 1);
    });

    test('fails with connectionClosed when the peer closes mid-transaction',
        () async {
      final camera = _FakeCamera(onRequest: (req, cam) {
        cam.transport.closeFromPeer();
      });
      final engine = await _open(camera);

      await expectLater(
        engine.execute(opCode: 0x1002),
        throwsA(isA<TransactionException>().having(
            (e) => e.kind, 'kind', TransactionErrorKind.connectionClosed)),
      );
    });
  });
}

Future<TransactionEngine> _open(
  _FakeCamera camera, {
  Duration timeout = const Duration(seconds: 1),
  int maxRetries = 0,
  Duration retryDelay = const Duration(milliseconds: 10),
  List<String>? logs,
}) async {
  final engine = TransactionEngine(
    camera.transport,
    defaultTimeout: timeout,
    maxRetries: maxRetries,
    retryDelay: retryDelay,
    onLog: logs?.add,
  );
  await engine.open();
  addTearDown(engine.close);
  return engine;
}

class _FakeCamera {
  _FakeCamera({this.onRequest});

  final void Function(OperationRequest req, _FakeCamera cam)? onRequest;
  late final _MemTransport transport = _MemTransport(_onSend);

  final List<OperationRequest> requests = <OperationRequest>[];
  final List<int> tids = <int>[];
  final List<String> events = <String>[];
  final List<StartDataPacket> startDataPackets = <StartDataPacket>[];
  final List<DataPacket> endDataPackets = <DataPacket>[];
  int probeResponses = 0;
  OperationRequest? _pendingDataOut;

  final PtpIpFrameDecoder _decoder = PtpIpFrameDecoder();

  void _onSend(Uint8List data) {
    for (final frame in _decoder.add(data)) {
      switch (frame.type) {
        case PacketType.operationRequest:
          final req = OperationRequest.decode(frame.payload);
          requests.add(req);
          tids.add(req.transactionId);
          events.add('req:${req.transactionId}');
          if (req.dataPhase == DataPhase.dataOut) {
            // A real camera waits for the DataOut phase to finish first.
            _pendingDataOut = req;
          } else {
            onRequest?.call(req, this);
          }
        case PacketType.startData:
          final packet = StartDataPacket.decode(frame.payload);
          startDataPackets.add(packet);
          events.add('startData:${packet.transactionId}');
        case PacketType.endData:
          final packet = DataPacket.decode(frame.payload);
          endDataPackets.add(packet);
          events.add('endData:${packet.transactionId}');
          final pending = _pendingDataOut;
          if (pending != null) {
            _pendingDataOut = null;
            onRequest?.call(pending, this);
          }
        case PacketType.probeResponse:
          probeResponses++;
      }
    }
  }

  void respond(
    OperationRequest req, {
    int code = ResponseCode.ok,
    List<int> params = const <int>[],
    int? tid,
  }) {
    final id = tid ?? req.transactionId;
    events.add('resp:$id');
    send(
      PacketType.operationResponse,
      OperationResponse(
        responseCode: code,
        transactionId: id,
        params: params,
      ).encode(includeDataPhase: false),
    );
  }

  void send(int type, List<int> payload) =>
      transport.push(encodeFrame(type, payload));
}

class _MemTransport implements Transport {
  _MemTransport(this._onSend);

  final void Function(Uint8List data) _onSend;
  final StreamController<Uint8List> _incoming = StreamController<Uint8List>();

  @override
  Future<void> connect() async {}

  @override
  Future<void> send(Uint8List data) async {
    _onSend(data);
  }

  @override
  Stream<Uint8List> get incoming => _incoming.stream;

  @override
  Future<void> close() async {
    if (!_incoming.isClosed) unawaited(_incoming.close());
  }

  void push(List<int> bytes) {
    if (!_incoming.isClosed) _incoming.add(Uint8List.fromList(bytes));
  }

  void closeFromPeer() {
    if (!_incoming.isClosed) unawaited(_incoming.close());
  }
}
