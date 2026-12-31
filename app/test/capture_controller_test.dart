import 'dart:async';

import 'package:fifty_ni_image/data/capture_controller.dart';
import 'package:fifty_ni_image/data/live_view_controller.dart';
import 'package:fifty_ni_image/features/liveview/live_view_page.dart';
import 'package:fifty_ni_image/features/liveview/property_panel.dart';
import 'package:fifty_ni_image/l10n/tables.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phonekit/phonekit.dart';
import 'package:protocol/protocol.dart';

import 'support/fake_capture_session.dart';

const ValueKey<String> _shutterKey = ValueKey<String>('shutter-button');
const ValueKey<String> _recordKey = ValueKey<String>('record-button');
const ValueKey<String> _paramsKey = ValueKey<String>('open-params');

/// Builds a [CaptureController] with zero delays and short confirm timeouts.
CaptureController _fastCapture(
  FakeCaptureSession session, {
  ExclusiveRunner? runExclusive,
}) {
  return CaptureController(
    session,
    runExclusive: runExclusive,
    shooting: ShootingController(
      session,
      wait: (_) async {},
      postViewPollInterval: const Duration(milliseconds: 5),
      postViewTimeout: const Duration(milliseconds: 300),
      postViewChunkSize: 64,
      // The remaining-shot counter never moves in these fakes, so the
      // confirmation window must be short.
      shotConfirmTimeout: const Duration(milliseconds: 60),
      shotPollInterval: const Duration(milliseconds: 5),
    ),
    recording: RecordingController(
      session,
      wait: (_) async {},
      pollInterval: const Duration(milliseconds: 5),
      confirmTimeout: const Duration(milliseconds: 300),
    ),
    editor: PropertyEditor(
      session,
      pollInterval: const Duration(milliseconds: 5),
    ),
  );
}

DevicePropertySet _panelProps() => DevicePropertySet(<DevicePropertyRecord>[
      enumProp(DevicePropCode.fNumber,
          values: <int>[280, 400, 560], current: 280),
      enumProp(
        DevicePropCode.isoSensitivity,
        values: <int>[100, 0xFFFFFF],
        current: 0xFFFFFF,
      ),
      rangeProp(
        DevicePropCode.exposureProgramMode,
        min: 0,
        max: 5,
        current: 1,
      ),
      intProp(DevicePropCode.batteryRemaining, 71),
      intProp(DevicePropCode.mediaSlot1RemainingNumberShots, 1809),
      intProp(DevicePropCode.liveViewStatus, 1),
      rangeProp(
        DevicePropCode.shootingFileInfo,
        min: 0,
        max: 0xFFFF,
        current: 0,
      ),
    ]);

/// Stands in for a sequence stuck on dead PTP transactions (camera Wi-Fi lost).
Future<T> _neverRun<T>(Future<T> Function() action) => Completer<T>().future;

void main() {
  group('CaptureController (M4 app layer)', () {
    test('快门释放后立即回报「已拍摄」，不等预览下载', () async {
      final session = FakeCaptureSession(
        properties: DevicePropertySet(<DevicePropertyRecord>[
          // 已合焦：合焦门控走缓存快路径，不会拖慢这次拍摄。
          intProp(DevicePropCode.focusIndication, 2),
        ]),
      );
      // 预览对象只有快门之后才出现，和真机一致。
      session.onControl = (code, value) {
        if (code == ControlCode.s2Button && value == ControlValue.buttonUp) {
          session.objectInfos[PostViewClient.postViewHandle] =
              postViewObjectInfo(kTestJpeg.length);
          session.partialPayloads[PostViewClient.postViewHandle] = kTestJpeg;
        }
      };
      final messages = <String>[];
      final capture = CaptureController(session);
      capture.addListener(() {
        final message = capture.captureMessage;
        if (message != null) messages.add(message);
      });
      addTearDown(capture.dispose);

      await capture.captureStill();

      expect(messages, contains('已拍摄 · 正在取预览…'));
      expect(capture.postView, isNotNull);
      expect(capture.captureMessage, contains('已拍摄'));
    });

    test('三阶段反馈：快门已发出 → 确认出片 → 已拍摄，且诊断日志可收集',
        () async {
      final session = FakeCaptureSession(
        properties: DevicePropertySet(<DevicePropertyRecord>[
          intProp(DevicePropCode.focusIndication, 2),
        ]),
      );
      session.onControl = (code, value) {
        if (code == ControlCode.s2Button && value == ControlValue.buttonUp) {
          session.objectInfos[PostViewClient.postViewHandle] =
              postViewObjectInfo(kTestJpeg.length);
          session.partialPayloads[PostViewClient.postViewHandle] = kTestJpeg;
        }
      };
      final sink = <String>[];
      final messages = <String>[];
      final capture = CaptureController(session, onCaptureLog: sink.add);
      capture.addListener(() {
        final message = capture.captureMessage;
        if (message != null) messages.add(message);
      });
      addTearDown(capture.dispose);

      await capture.captureStill();

      expect(messages.first, '快门已发出 · 正在确认出片…',
          reason: '0x2001 OK 不得提前报「已拍摄」，实际：$messages');
      expect(messages, contains('已拍摄 · 正在取预览…'));
      expect(messages.indexOf('快门已发出 · 正在确认出片…'),
          lessThan(messages.indexOf('已拍摄 · 正在取预览…')));
      expect(capture.captureLogs, isNotEmpty);
      expect(capture.captureLogs.first, startsWith('[cap] '));
      expect(sink, isNotEmpty);
      expect(sink.first, startsWith('[cap] '));
    });

    test('captureStill settles with a link hint when the sequence stalls',
        () async {
      final session = FakeCaptureSession(properties: _panelProps());
      final capture = CaptureController(
        session,
        captureTimeout: const Duration(milliseconds: 20),
        runExclusive: _neverRun,
      );
      addTearDown(capture.dispose);

      await capture.captureStill();

      expect(capture.isCapturing, isFalse);
      expect(capture.captureFailed, isTrue);
      expect(capture.captureMessage, contains('拍摄超时'));
      expect(capture.captureMessage, contains('相机网络'));
      expect(session.controlCalls, isEmpty);
    });
    test('captureStill runs S1/S2 sequence and holds the PostView preview',
        () async {
      final session = FakeCaptureSession(properties: _panelProps());
      session.onControl = (code, value) {
        if (code == ControlCode.s2Button && value == ControlValue.buttonDown) {
          session.updateProperty(
            DevicePropCode.shootingFileInfo,
            0x8001,
          );
          // The PostView object appears only once the shot is taken.
          session.objectInfos[PostViewClient.postViewHandle] =
              postViewObjectInfo(kTestJpeg.length);
          session.partialPayloads[PostViewClient.postViewHandle] = kTestJpeg;
        }
      };
      final capture = _fastCapture(session);
      addTearDown(capture.dispose);

      await capture.captureStill();

      expect(capture.captureFailed, isFalse);
      expect(capture.isCapturing, isFalse);
      expect(capture.postView, isNotNull);
      expect(capture.postView!.filename, 'postview.jpg');
      expect(capture.postView!.jpeg, kTestJpeg);
      expect(capture.captureMessage, contains('已拍摄'));
      expect(
        session.controlCalls.map((c) => (c.code, c.value)).toList(),
        <(int, int)>[
          (ControlCode.s1Button, ControlValue.buttonDown),
          (ControlCode.s2Button, ControlValue.buttonDown),
          (ControlCode.s2Button, ControlValue.buttonUp),
          (ControlCode.s1Button, ControlValue.buttonUp),
        ],
      );
      // Chunked download: 68-byte preview with 64-byte chunks -> two calls.
      expect(capture.postView!.declaredBytes, kTestJpeg.length);

      capture.dismissPostView();
      expect(capture.postView, isNull);
    });

    test('runExclusive wraps shutter and recording control sequences',
        () async {
      final session = FakeCaptureSession(properties: _panelProps());
      var pauses = 0;
      var resumes = 0;
      final capture = _fastCapture(
        session,
        runExclusive: <T>(Future<T> Function() action) async {
          pauses++;
          try {
            return await action();
          } finally {
            resumes++;
          }
        },
      );
      addTearDown(capture.dispose);

      await capture.captureStill();
      expect(pauses, 1);
      expect(resumes, 1);

      await capture.toggleRecording();
      expect(pauses, 2);
      expect(resumes, 2);
    });

    test(
        'captureStill failure surfaces stage and hint, never keeps buttons down',
        () async {
      final session = FakeCaptureSession(properties: _panelProps());
      session.controlRejections[ControlCode.s2Button] = 0x200F;
      final capture = _fastCapture(session);
      addTearDown(capture.dispose);

      await capture.captureStill();

      expect(capture.captureFailed, isTrue);
      expect(capture.postView, isNull);
      expect(capture.captureMessage, contains('S2 全按'));
      expect(capture.captureMessage, contains('相机拒绝'));
      // S1 down was accepted, S2 down rejected, then S2 up + S1 up attempted.
      expect(
        session.controlCalls.map((c) => (c.code, c.value)).toList(),
        <(int, int)>[
          (ControlCode.s1Button, ControlValue.buttonDown),
          (ControlCode.s1Button, ControlValue.buttonUp),
        ],
      );
    });

    test('toggleRecording starts and stops via MovieRecButton with 0xD21D',
        () async {
      final session = FakeCaptureSession(
        properties: DevicePropertySet(<DevicePropertyRecord>[
          rangeProp(DevicePropCode.movieRecordingState,
              min: 0, max: 2, current: 0),
          rangeProp(
            DevicePropCode.recordingTime,
            min: 0,
            max: 0xFFFFFFFF,
            current: 0,
            dataType: PropertyDataType.uint32,
            isEnable: PropertyEnableStatus.disabled,
          ),
        ]),
      );
      session.onControl = (code, value) {
        if (code == ControlCode.movieRecButton &&
            value == ControlValue.buttonDown) {
          final current =
              session.properties.intValue(DevicePropCode.movieRecordingState) ??
                  0;
          session.updateProperty(
            DevicePropCode.movieRecordingState,
            current == 0 ? 1 : 0,
          );
        }
      };
      final capture = _fastCapture(session);
      addTearDown(capture.dispose);
      expect(capture.isRecording, isFalse);

      await capture.toggleRecording();
      expect(capture.isRecording, isTrue);
      expect(capture.recordingFailed, isFalse);
      expect(capture.recordingMessage, contains('开始录像'));
      expect(capture.isRecordingBusy, isFalse);
      expect(
        session.controlCalls.map((c) => (c.code, c.value)).toList(),
        <(int, int)>[
          (ControlCode.movieRecButton, ControlValue.buttonDown),
          (ControlCode.movieRecButton, ControlValue.buttonUp),
        ],
      );

      await capture.toggleRecording();
      expect(capture.isRecording, isFalse);
      expect(capture.recordingMessage, '已停止录像');
      expect(session.controlCalls.length, 4);
    });

    test('toggleRecording failure reports stage and hint', () async {
      final session = FakeCaptureSession(
        properties: DevicePropertySet(<DevicePropertyRecord>[
          rangeProp(DevicePropCode.movieRecordingState,
              min: 0, max: 2, current: 0),
        ]),
      );
      session.controlRejections[ControlCode.movieRecButton] = 0x200F;
      final capture = _fastCapture(session);
      addTearDown(capture.dispose);

      await capture.toggleRecording();

      expect(capture.recordingFailed, isTrue);
      expect(capture.isRecording, isFalse);
      expect(capture.recordingMessage, contains('MovieRecButton 按下'));
      expect(capture.recordingMessage, contains('相机拒绝'));
    });

    test('writeProperty validates, writes 0x9205 and confirms from properties',
        () async {
      final session = FakeCaptureSession(properties: _panelProps());
      final capture = _fastCapture(session);
      addTearDown(capture.dispose);

      final control = capture.describe(DevicePropCode.fNumber)!;
      expect(control.isWritable, isTrue);
      expect(
        control.options.map((o) => o.label).toList(),
        <String>['F2.8', 'F4.0', 'F5.6'],
      );
      expect(capture.validate(DevicePropCode.fNumber, 400), isNull);
      expect(capture.validate(DevicePropCode.fNumber, 350), isNotNull);

      final result = await capture.writeProperty(DevicePropCode.fNumber, 400);
      expect(result, isNotNull);
      expect(result!.ok, isTrue);
      expect(result.confirmed, isTrue);
      expect(session.propertyWrites.single.code, DevicePropCode.fNumber);
      expect(session.propertyWrites.single.value, 400);
      expect(
        session.properties.intValue(DevicePropCode.fNumber),
        400,
      );
      expect(capture.writeResult(DevicePropCode.fNumber), isNotNull);
      expect(capture.isWriting(DevicePropCode.fNumber), isFalse);
      expect(propertyWriteResultText(result), '已写入并确认');
      expect(capture.describe(DevicePropCode.fNumber)!.currentLabel, 'F4.0');
    });

    test('writeProperty rejects invalid values before touching the camera',
        () async {
      final session = FakeCaptureSession(properties: _panelProps());
      final capture = _fastCapture(session);
      addTearDown(capture.dispose);

      final result = await capture.writeProperty(DevicePropCode.fNumber, 350);
      expect(result!.ok, isFalse);
      expect(result.confirmed, isFalse);
      expect(session.propertyWrites, isEmpty);
      expect(propertyWriteResultText(result), startsWith('写入失败：'));

      // Read-only property is reported with its block reason.
      final readOnly = capture.describe(DevicePropCode.exposureProgramMode)!;
      expect(readOnly.isWritable, isFalse);
      expect(readOnly.writeBlockReason, isNotNull);
    });

    test('writeProperty maps camera rejection to a failed result', () async {
      final session = FakeCaptureSession(properties: _panelProps());
      session.propertyWriteRejections[DevicePropCode.fNumber] = 0x200F;
      final capture = _fastCapture(session);
      addTearDown(capture.dispose);

      final result = await capture.writeProperty(DevicePropCode.fNumber, 400);
      expect(result!.ok, isFalse);
      expect(result.responseCode, 0x200F);
      expect(propertyWriteResultText(result), contains('相机拒绝'));
    });

    test('未出片时按相机状态给出可执行原因，而不是笼统报错', () async {
      final session = FakeCaptureSession(
        properties: DevicePropertySet(<DevicePropertyRecord>[
          // 0xD213 = 1：机身没有报告合焦。
          intProp(DevicePropCode.focusIndication, 1),
          intProp(DevicePropCode.mediaSlot1RemainingNumberShots, 1809),
        ]),
      );
      final capture = CaptureController(
        session,
        shooting: ShootingController(
          session,
          wait: (_) async {},
          shotConfirmTimeout: const Duration(milliseconds: 60),
          shotPollInterval: const Duration(milliseconds: 5),
          fallbackRequestOneShooting: false,
          postViewTimeout: const Duration(milliseconds: 60),
        ),
      );
      addTearDown(capture.dispose);

      await capture.captureStill();

      expect(capture.captureFailed, isTrue);
      expect(capture.captureMessage, contains('拍照失败'));
      expect(capture.captureMessage, contains('未确认合焦'));
      expect(capture.captureMessage, contains('对焦'));
    });

    test('拍照前自动停止录像：录像中机身不响应静态快门', () async {
      final session = FakeCaptureSession(
        properties: DevicePropertySet(<DevicePropertyRecord>[
          intProp(DevicePropCode.focusIndication, 2),
          rangeProp(DevicePropCode.movieRecordingState,
              min: 0, max: 2, current: 1),
        ]),
      );
      session.onControl = (code, value) {
        if (code == ControlCode.movieRecButton &&
            value == ControlValue.buttonDown) {
          session.updateProperty(DevicePropCode.movieRecordingState, 0);
        }
        if (code == ControlCode.s2Button &&
            value == ControlValue.buttonUp) {
          session.objectInfos[PostViewClient.postViewHandle] =
              postViewObjectInfo(kTestJpeg.length);
          session.partialPayloads[PostViewClient.postViewHandle] = kTestJpeg;
        }
      };
      final capture = CaptureController(
        session,
        shooting: ShootingController(
          session,
          wait: (_) async {},
          postViewPollInterval: const Duration(milliseconds: 5),
          postViewTimeout: const Duration(milliseconds: 300),
          postViewChunkSize: 64,
          shotConfirmTimeout: const Duration(milliseconds: 60),
          shotPollInterval: const Duration(milliseconds: 5),
        ),
        recording: RecordingController(
          session,
          wait: (_) async {},
          pollInterval: const Duration(milliseconds: 5),
          confirmTimeout: const Duration(milliseconds: 300),
        ),
      );
      addTearDown(capture.dispose);

      await capture.captureStill();

      expect(
        session.controlCalls.map((c) => c.code),
        contains(ControlCode.movieRecButton),
      );
      expect(capture.postView, isNotNull);
      expect(capture.captureMessage, contains('已拍摄'));
    });

    test('相机处于内容传送模式时拍摄前自动退出，快门恢复可用', () async {
      final session = FakeCaptureSession(
        properties: DevicePropertySet(<DevicePropertyRecord>[
          intProp(DevicePropCode.focusIndication, 2),
          intProp(DevicePropCode.contentsTransferEnableStatus, 1),
        ]),
      );
      final capture = CaptureController(
        session,
        shooting: ShootingController(
          session,
          wait: (_) async {},
          fallbackRequestOneShooting: false,
          postViewTimeout: const Duration(milliseconds: 60),
        ),
      );
      addTearDown(capture.dispose);

      await capture.captureStill();

      expect(session.contentsTransferCalls, hasLength(1));
      expect(session.contentsTransferCalls.single.mode, 0);
      expect(session.contentsTransferCalls.single.selectType, 2);
    });
  });

  group('LiveViewPage capture UI', () {
    Future<LiveViewController> pumpPage(
      WidgetTester tester,
      FakeCaptureSession session,
    ) async {
      L10n.init('zh', tables: kTranslationTables);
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
            captureControllerFactory: (s) =>
                _fastCapture(s as FakeCaptureSession),
          ),
        ),
      );
      await controller.open(host: '192.168.122.1');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();
      return controller;
    }

    Future<void> disposePage(
      WidgetTester tester,
      LiveViewController controller,
    ) async {
      await tester.pumpWidget(const SizedBox());
      unawaited(controller.close());
      controller.dispose();
      await tester.pump();
    }

    testWidgets(
        'shows shutter / record / parameter controls and PostView dialog',
        (tester) async {
      final session = FakeCaptureSession(properties: _panelProps());
      session.onControl = (code, value) {
        if (code == ControlCode.s2Button && value == ControlValue.buttonDown) {
          session.updateProperty(
            DevicePropCode.shootingFileInfo,
            0x8001,
          );
          session.objectInfos[PostViewClient.postViewHandle] =
              postViewObjectInfo(kTestJpeg.length);
          session.partialPayloads[PostViewClient.postViewHandle] = kTestJpeg;
        }
      };
      final controller = await pumpPage(tester, session);

      expect(find.byKey(_shutterKey), findsOneWidget);
      expect(find.byKey(_recordKey), findsOneWidget);
      expect(find.byKey(_paramsKey), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);

      await tester.tap(find.byKey(_shutterKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.byKey(const ValueKey<String>('post-view-dialog')),
          findsOneWidget);
      expect(find.text('拍摄预览'), findsOneWidget);
      expect(find.textContaining('postview.jpg · 1 KB'), findsOneWidget);
      expect(find.byType(Image), findsNWidgets(2));

      await tester.tap(find.text('关闭'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
          find.byKey(const ValueKey<String>('post-view-dialog')), findsNothing);
      expect(find.textContaining('已拍摄'), findsOneWidget);

      await disposePage(tester, controller);
    });

    testWidgets('shutter failure shows the capture hint inline',
        (tester) async {
      final session = FakeCaptureSession(properties: _panelProps());
      session.controlRejections[ControlCode.s2Button] = 0x200F;
      final controller = await pumpPage(tester, session);

      await tester.tap(find.byKey(_shutterKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();

      expect(
          find.byKey(const ValueKey<String>('post-view-dialog')), findsNothing);
      final message = tester.widget<Text>(
        find.byKey(const ValueKey<String>('capture-message')),
      );
      expect(message.data, contains('S2 全按'));
      expect(message.data, contains('相机拒绝'));

      await disposePage(tester, controller);
    });

    testWidgets('record button toggles recording and shows the indicator',
        (tester) async {
      final session = FakeCaptureSession(
        properties: DevicePropertySet(<DevicePropertyRecord>[
          enumProp(DevicePropCode.fNumber,
              values: <int>[280, 400], current: 280),
          rangeProp(DevicePropCode.movieRecordingState,
              min: 0, max: 2, current: 0),
          intProp(DevicePropCode.liveViewStatus, 1),
        ]),
      );
      session.onControl = (code, value) {
        if (code == ControlCode.movieRecButton &&
            value == ControlValue.buttonDown) {
          final current =
              session.properties.intValue(DevicePropCode.movieRecordingState) ??
                  0;
          session.updateProperty(
            DevicePropCode.movieRecordingState,
            current == 0 ? 1 : 0,
          );
        }
      };
      final controller = await pumpPage(tester, session);
      expect(find.byKey(const ValueKey<String>('recording-indicator')),
          findsNothing);

      await tester.tap(find.byKey(_recordKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('recording-indicator')),
          findsOneWidget);
      expect(find.textContaining('录像中'), findsOneWidget);

      await tester.tap(find.byKey(_recordKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('recording-indicator')),
          findsNothing);
      expect(find.text('已停止录像'), findsOneWidget);

      await disposePage(tester, controller);
    });

    testWidgets('parameter panel lists values and writes the picked option',
        (tester) async {
      final session = FakeCaptureSession(properties: _panelProps());
      final controller = await pumpPage(tester, session);

      await tester.tap(find.byKey(_paramsKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('相机参数'), findsOneWidget);
      expect(find.textContaining('光圈 · F2.8'), findsOneWidget);
      expect(find.textContaining('ISO · AUTO'), findsOneWidget);
      expect(find.textContaining('拍摄模式 · M'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('param-5007')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('F4.0'), findsOneWidget);
      expect(find.text('F5.6'), findsOneWidget);

      await tester.tap(find.text('F4.0'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(session.propertyWrites.length, 1);
      expect(session.propertyWrites.single.code, DevicePropCode.fNumber);
      expect(session.propertyWrites.single.value, 400);
      expect(find.textContaining('光圈 · F4.0'), findsOneWidget);
      expect(find.text('已写入并确认'), findsOneWidget);
      // Status strip reflects the new aperture after refreshStatus().
      expect(find.text('F4.0'), findsOneWidget);

      await disposePage(tester, controller);
    });
  });
}
