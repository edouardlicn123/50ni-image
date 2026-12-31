import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fifty_ni_image/data/live_view_controller.dart';
import 'package:fifty_ni_image/features/liveview/live_view_page.dart';
import 'package:fifty_ni_image/l10n/tables.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phonekit/phonekit.dart';
import 'package:protocol/protocol.dart';

/// A real, decodable 16x16 JPEG so `Image.memory` works in widget tests.
final Uint8List _kTestJpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDABALDA4MChAODQ4SERATGCgaGBYWGDEjJR0oOjM9PDkzODdASFxOQERXRTc4UG1RV19iZ2hnPk1xeXBkeFxlZ2P/2wBDARESEhgVGC8aGi9jQjhCY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2P/wAARCAAQABADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDGoooriPQP/9k=',
);

Uint8List _sonyFrame(Uint8List jpeg) {
  final out = Uint8List(16 + jpeg.length);
  final bd = ByteData.sublistView(out);
  bd.setUint32(0, 16, Endian.little);
  bd.setUint32(4, jpeg.length, Endian.little);
  out.setRange(16, 16 + jpeg.length, jpeg);
  return out;
}

DevicePropertyRecord _intProp(int code, int value) => DevicePropertyRecord(
      code: code,
      dataType: PropertyDataType.int32,
      getSet: PropertyGetSet.read,
      isEnable: PropertyEnableStatus.enabled,
      defaultValue: 0,
      currentValue: value,
    );

DevicePropertySet _goldenProps({int battery = 71}) => DevicePropertySet(
      <DevicePropertyRecord>[
        _intProp(DevicePropCode.batteryRemaining, battery),
        _intProp(DevicePropCode.batteryLevelIndicator, 6),
        _intProp(DevicePropCode.mediaSlot1RemainingNumberShots, 1809),
        _intProp(DevicePropCode.exposureProgramMode, 1),
        _intProp(DevicePropCode.isoSensitivity, 0xFFFFFF),
        _intProp(DevicePropCode.fNumber, 280),
        _intProp(DevicePropCode.shutterSpeed, 65786),
        _intProp(DevicePropCode.exposureBiasCompensation, 0),
        _intProp(DevicePropCode.whiteBalance, 2),
        _intProp(DevicePropCode.liveViewStatus, 1),
      ],
    );

DevicePropertySet _propsWithAlwaysConnected(int value) => DevicePropertySet(
      <DevicePropertyRecord>[
        ..._goldenProps().records,
        _intProp(DevicePropCode.wifiPowerOffEnableStatus, value),
      ],
    );

class _FakeSession implements LiveSession {
  _FakeSession({
    DevicePropertySet? properties,
    Uint8List? payload,
    this.responseCode = ResponseCode.ok,
  })  : _properties = properties ?? _goldenProps(),
        _payload = payload ?? _sonyFrame(_kTestJpeg);

  final StreamController<CameraEvent> _events =
      StreamController<CameraEvent>.broadcast();
  DevicePropertySet _properties;
  final Uint8List _payload;
  int responseCode;

  int getObjectCalls = 0;
  int refreshCalls = 0;
  bool closed = false;

  /// When set, `refreshProperties` waits for it (tests in-flight coalescing).
  Completer<void>? refreshGate;

  void emitEvent(int code) {
    _events.add(CameraEvent(code: code, transactionId: 0));
  }

  void setProperties(DevicePropertySet next) => _properties = next;

  @override
  Stream<CameraEvent> get events => _events.stream;

  @override
  DevicePropertySet get properties => _properties;

  @override
  Future<TransactionResult> getObject(int handle) async {
    getObjectCalls++;
    return TransactionResult(
      transactionId: getObjectCalls,
      responseCode: responseCode,
      params: const <int>[],
      data: responseCode == ResponseCode.ok ? _payload : Uint8List(0),
    );
  }

  @override
  Future<TransactionResult> controlDevice(
    int controlCode,
    int value, {
    int width = 2,
    String? label,
  }) async =>
      TransactionResult(
        transactionId: 0,
        responseCode: ResponseCode.ok,
        params: const <int>[],
        data: Uint8List(0),
      );

  @override
  Future<PtpObjectInfo> getObjectInfo(int handle) =>
      throw UnimplementedError('live view fake does not fetch objects');

  @override
  Future<TransactionResult> getPartialObject(
          int handle, int offset, int size) =>
      throw UnimplementedError('live view fake does not fetch partial objects');

  @override
  Future<TransactionResult> freeObjectHandle() =>
      throw UnimplementedError('live view fake does not free object handles');

  @override
  Future<TransactionResult> setProperty(int code, Object value) =>
      throw UnimplementedError('live view fake does not write properties');

  @override
  Future<TransactionResult> setContentsTransferMode({
    int mode = 0,
    int selectType = 2,
    int additionalInfo = 0,
  }) async =>
      TransactionResult(
        transactionId: 0,
        responseCode: ResponseCode.ok,
        params: const <int>[],
        data: Uint8List(0),
      );

  @override
  Future<int> refreshProperties({bool changesOnly = true}) async {
    refreshCalls++;
    final gate = refreshGate;
    if (gate != null) await gate.future;
    return _properties.length;
  }

  @override
  Future<void> close() async {
    closed = true;
    // Fire and forget: awaiting an async broadcast controller's close in a
    // widget test's fake-async zone never completes.
    unawaited(_events.close());
  }
}

Future<void> _settle([int ms = 30]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('LiveViewController', () {
    test('opens a persistent session, starts polling and publishes status',
        () async {
      final session = _FakeSession();
      final controller = LiveViewController(
        sessionOpener: (host, port, store, log) async => session,
        guidStore: MemoryGuidStore(),
        frameInterval: const Duration(milliseconds: 5),
      );
      addTearDown(controller.dispose);

      await controller.open(host: '192.168.122.1');
      expect(controller.isConnected, isTrue);
      expect(controller.isStarting, isFalse);
      expect(controller.isLive, isTrue);
      expect(controller.error, isNull);

      final status = controller.status;
      expect(status.batteryLabel, '71%');
      expect(status.remainingShotsLabel, '1809');
      expect(status.exposureModeLabel, 'M');
      expect(status.isoLabel, 'AUTO');
      expect(status.fNumberLabel, 'F2.8');
      expect(status.shutterLabel, '1/250 s');
      expect(status.exposureBiasLabel, '0.0 EV');
      expect(status.whiteBalanceLabel, 'AWB');

      final frame = await controller.frames.first.timeout(
        const Duration(seconds: 2),
      );
      expect(frame.jpeg, _kTestJpeg);
      expect(frame.headerSize, 16);
      expect(session.getObjectCalls, greaterThan(0));

      await controller.close();
      expect(controller.isConnected, isFalse);
      expect(controller.isLive, isFalse);
      expect(session.closed, isTrue);
    });

    test('property-change events refresh status and coalesce bursts', () async {
      final session = _FakeSession();
      final controller = LiveViewController(
        sessionOpener: (host, port, store, log) async => session,
        guidStore: MemoryGuidStore(),
        frameInterval: const Duration(milliseconds: 5),
      );
      addTearDown(controller.dispose);
      await controller.open(host: '192.168.122.1');

      session.setProperties(_goldenProps(battery: 50));
      // Unrelated event is ignored.
      session.emitEvent(0x4002);
      await _settle(10);
      expect(session.refreshCalls, 0);
      expect(controller.status.batteryLabel, '71%');

      // Hold the first refresh in flight; a burst of 0xC203 + 0x4006 events
      // arriving meanwhile collapses into one follow-up pass, never more.
      final gate = Completer<void>();
      session.refreshGate = gate;
      session.emitEvent(0xC203);
      await _settle(10);
      expect(session.refreshCalls, 1);

      session.emitEvent(0x4006);
      session.emitEvent(0xC203);
      session.emitEvent(0x4006);
      await _settle(10);
      expect(session.refreshCalls, 1);

      final followUp = Completer<void>();
      session.refreshGate = followUp;
      gate.complete();
      await _settle(10);
      expect(session.refreshCalls, 2);
      followUp.complete();
      session.refreshGate = null;
      await _settle(10);
      expect(session.refreshCalls, 2);
      expect(controller.status.batteryLabel, '50%');
    });

    test('camera-side keep-alive refreshes properties and reads 0xD296',
        () async {
      final session = _FakeSession(properties: _propsWithAlwaysConnected(0));
      final controller = LiveViewController(
        sessionOpener: (host, port, store, log) async => session,
        guidStore: MemoryGuidStore(),
        frameInterval: const Duration(milliseconds: 5),
        keepAliveInterval: const Duration(milliseconds: 20),
      );
      addTearDown(controller.dispose);
      await controller.open(host: '192.168.122.1');
      await _settle(100);
      expect(session.refreshCalls, greaterThan(0));
      expect(controller.alwaysConnected, isTrue);
      expect(controller.logs.any((l) => l.contains('常时连接')), isTrue);

      session.setProperties(_propsWithAlwaysConnected(1));
      await _settle(100);
      expect(controller.alwaysConnected, isFalse);
      expect(controller.logs.any((l) => l.contains('未开启')), isTrue);

      await controller.close();
      final callsAtClose = session.refreshCalls;
      await _settle(100);
      expect(session.refreshCalls, callsAtClose);
    });

    test('pause stops polling and resume restarts it without losing live',
        () async {
      final session = _FakeSession();
      final controller = LiveViewController(
        sessionOpener: (host, port, store, log) async => session,
        guidStore: MemoryGuidStore(),
        frameInterval: const Duration(milliseconds: 5),
      );
      addTearDown(controller.dispose);
      await controller.open(host: '192.168.122.1');
      await _settle(20);

      await controller.pause();
      expect(controller.isLive, isFalse);
      final callsAtPause = session.getObjectCalls;
      await _settle(30);
      expect(session.getObjectCalls, callsAtPause);

      await controller.resume();
      expect(controller.isLive, isTrue);
      await _settle(30);
      expect(session.getObjectCalls, greaterThan(callsAtPause));
      // Single loop: ~6 calls per 30ms at 5ms interval, not double that.
      expect(session.getObjectCalls - callsAtPause, lessThan(12));
    });

    test('runWithPollingPaused 独占命令通道：保活与 0xC203 刷新均让路', () async {
      final session = _FakeSession();
      final controller = LiveViewController(
        sessionOpener: (host, port, store, log) async => session,
        guidStore: MemoryGuidStore(),
        frameInterval: const Duration(milliseconds: 5),
        keepAliveInterval: const Duration(milliseconds: 30),
      );
      addTearDown(controller.dispose);
      await controller.open(host: '192.168.122.1');
      await _settle(10);
      final before = session.refreshCalls;

      await controller.runWithPollingPaused(() async {
        // 两轮保活周期 + 事件驱动的 0x9209 刷新都必须被抑制。
        await _settle(70);
        session.emitEvent(0xC203);
        await _settle(10);
        expect(
          session.refreshCalls,
          before,
          reason: '拍摄期间不得与快门事务争用命令通道',
        );
      });

      await _settle(5);
      expect(
        session.refreshCalls,
        before + 1,
        reason: '独占结束后补一次属性刷新，消费延迟的事件',
      );
    });

    test('socketSessionOpener 默认使用 A7C 2.03 实测的 OpenSession(1)', () {
      expect(kDefaultSocketSessionMode, SessionMode.ptp);
    });

    test('opener failure surfaces error and leaves controller closed',
        () async {
      final controller = LiveViewController(
        sessionOpener: (host, port, store, log) async =>
            throw StateError('camera unreachable'),
        guidStore: MemoryGuidStore(),
      );
      addTearDown(controller.dispose);
      await controller.open(host: '192.168.122.1');
      expect(controller.error, contains('camera unreachable'));
      expect(controller.isConnected, isFalse);
      expect(controller.isLive, isFalse);
      expect(controller.isStarting, isFalse);
    });

    test('non-OK GetObject errors stop the poller after the error budget',
        () async {
      final session = _FakeSession(responseCode: 0x2009);
      final controller = LiveViewController(
        sessionOpener: (host, port, store, log) async => session,
        guidStore: MemoryGuidStore(),
        frameInterval: const Duration(milliseconds: 2),
        maxConsecutiveErrors: 2,
      );
      addTearDown(controller.dispose);
      await controller.open(host: '192.168.122.1');
      await _settle(60);
      expect(session.getObjectCalls, greaterThanOrEqualTo(2));
      expect(controller.isLive, isFalse);
      expect(controller.error, contains('取景轮询已停止'));
      expect(controller.error, contains('0x2009'));
    });

    test('reopens the PTP session after the camera link comes back', () async {
      final broken = _FakeSession(responseCode: 0x2009);
      final healthy = _FakeSession();
      var opens = 0;
      final controller = LiveViewController(
        sessionOpener: (host, port, store, log) async {
          opens++;
          return opens == 1 ? broken : healthy;
        },
        guidStore: MemoryGuidStore(),
        frameInterval: const Duration(milliseconds: 2),
        maxConsecutiveErrors: 2,
      );
      addTearDown(controller.dispose);
      await controller.open(host: '192.168.122.1');
      await _settle(60);
      expect(controller.isLive, isFalse);

      // First recovery attempt is scheduled 500ms after the fatal error.
      await _settle(700);
      expect(opens, greaterThanOrEqualTo(2));
      expect(controller.isLive, isTrue);
    });
  });

  group('LiveViewPage', () {
    testWidgets('renders connection state, frames and the status strip',
        (tester) async {
      L10n.init('zh', tables: kTranslationTables);
      final session = _FakeSession();
      final controller = LiveViewController(
        sessionOpener: (host, port, store, log) async => session,
        guidStore: MemoryGuidStore(),
        frameInterval: const Duration(milliseconds: 5),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.themeData(AppTheme.byId('light')),
          home: LiveViewPage(
            host: '192.168.122.1',
            controller: controller,
          ),
        ),
      );

      expect(find.text('实时取景'), findsOneWidget);
      expect(find.text('等待取景帧…'), findsOneWidget);

      await controller.open(host: '192.168.122.1');
      await tester.pump();
      // Advance fake time so the poller emits at least one frame.
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();

      expect(find.byType(Image), findsOneWidget);
      expect(find.text('71%'), findsOneWidget);
      expect(find.text('1809'), findsOneWidget);
      expect(find.text('M'), findsOneWidget);
      expect(find.text('AUTO'), findsOneWidget);
      expect(find.text('F2.8'), findsOneWidget);
      expect(find.text('1/250 s'), findsOneWidget);
      expect(find.text('0.0 EV'), findsOneWidget);
      expect(find.text('AWB'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      unawaited(controller.close());
      controller.dispose();
    });

    testWidgets('pauses polling in background and resumes in foreground',
        (tester) async {
      L10n.init('zh', tables: kTranslationTables);
      final session = _FakeSession();
      final controller = LiveViewController(
        sessionOpener: (host, port, store, log) async => session,
        guidStore: MemoryGuidStore(),
        frameInterval: const Duration(milliseconds: 5),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.themeData(AppTheme.byId('light')),
          home: LiveViewPage(
            host: '192.168.122.1',
            controller: controller,
          ),
        ),
      );
      await controller.open(host: '192.168.122.1');
      await tester.pump();
      expect(controller.isLive, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(controller.isLive, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(controller.isLive, isTrue);

      await tester.pumpWidget(const SizedBox());
      unawaited(controller.close());
    });
  });
}
