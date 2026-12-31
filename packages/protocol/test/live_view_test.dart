import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

import 'support/fake_camera.dart';

Uint8List _jpeg({int fill = 0x11, int length = 12}) {
  final bytes = Uint8List(length);
  bytes[0] = 0xFF;
  bytes[1] = 0xD8;
  bytes[2] = 0xFF;
  for (var i = 3; i < length - 2; i++) {
    bytes[i] = fill;
  }
  bytes[length - 2] = 0xFF;
  bytes[length - 1] = 0xD9;
  return bytes;
}

Uint8List _sonyFrame(Uint8List jpeg, {int headerSize = 16}) {
  final w = ByteWriter()
    ..u32(headerSize)
    ..u32(jpeg.length);
  if (headerSize >= 16) {
    w..u32(0)..u32(0);
  }
  final head = w.toBytes();
  final padding = Uint8List(headerSize - head.length);
  return Uint8List.fromList(<int>[...head, ...padding, ...jpeg, 0, 0]);
}

void main() {
  group('extractLiveViewFrame', () {
    test('accepts raw JPEG starting at offset 0 with SOI', () {
      final jpeg = _jpeg();
      final payload = Uint8List.fromList(<int>[...jpeg, 0, 0, 0]);
      final frame = extractLiveViewFrame(payload);
      expect(frame.headerSize, 0);
      expect(frame.jpeg, hasLength(jpeg.length));
      expect(frame.jpeg[0], 0xFF);
      expect(frame.jpeg[1], 0xD8);
    });

    test('parses the 16-byte Sony header (zero-copy view)', () {
      final jpeg = _jpeg();
      final payload = _sonyFrame(jpeg, headerSize: 16);
      final frame = extractLiveViewFrame(payload);
      expect(frame.headerSize, 16);
      expect(frame.jpeg.length, jpeg.length);
      expect(frame.jpeg.offsetInBytes, 16);
      expect(frame.jpeg, jpeg);
      // Zero-copy: mutating the source payload is visible through the view.
      payload[16] = 0x42;
      expect(frame.jpeg[0], 0x42);
    });

    test('parses the 8-byte header variant', () {
      final jpeg = _jpeg();
      final payload = _sonyFrame(jpeg, headerSize: 8);
      final frame = extractLiveViewFrame(payload);
      expect(frame.headerSize, 8);
      expect(frame.jpeg, jpeg);
    });

    test('falls back to SOI/EOI scanning when header is invalid', () {
      final jpeg = _jpeg();
      final payload =
          Uint8List.fromList(<int>[0x01, 0x02, 0x03, 0x04, ...jpeg, 0x00]);
      final frame = extractLiveViewFrame(payload);
      expect(frame.headerSize, 4);
      expect(frame.jpeg, jpeg);
    });

    test('throws ProtocolFormatException when no JPEG exists', () {
      expect(
        () => extractLiveViewFrame(Uint8List.fromList(List<int>.filled(32, 0))),
        throwsA(isA<ProtocolFormatException>()),
      );
      expect(
        () => extractLiveViewFrame(Uint8List(2)),
        throwsA(isA<ProtocolFormatException>()),
      );
    });
  });

  group('CameraStatus.fromProperties', () {
    test('maps real ILCE-7C 2.03 golden dump values', () {
      final records = DevicePropertyCodec.decode(
        File('test/fixtures/a7c_2.03_properties.bin').readAsBytesSync(),
      );
      final status = CameraStatus.fromProperties(DevicePropertySet(records));
      expect(status.batteryLabel, '71%');
      expect(status.remainingShotsLabel, '1809');
      expect(status.exposureModeLabel, 'M');
      expect(status.isoLabel, 'AUTO');
      expect(status.fNumberLabel, 'F2.8');
      expect(status.shutterLabel, '1/250 s');
      expect(status.exposureBiasLabel, '0.0 EV');
      expect(status.whiteBalanceLabel, 'AWB');
      expect(status.isLiveViewEnabled, isTrue);
      expect(status.liveViewUrl, startsWith('http://192.168.122.1:60152/'));
    });

    test('shows em-dash for absent properties and raw hex for unknown modes',
        () {
      final status = CameraStatus.fromProperties(DevicePropertySet());
      expect(status.batteryLabel, '—');
      expect(status.remainingShotsLabel, '—');
      expect(status.fNumberLabel, '—');
      expect(status.isLiveViewEnabled, isFalse);
      expect(
        CameraStatus.formatExposureProgram(0x78051),
        '0x78051',
      );
    });

    test('decodes shutter speed numerator/denominator variants', () {
      expect(CameraStatus.formatShutterSpeed(null), '—');
      expect(CameraStatus.formatShutterSpeed(0), 'BULB');
      expect(CameraStatus.formatShutterSpeed(0xFFFFFF), 'AUTO');
      expect(CameraStatus.formatShutterSpeed(0x012C000A), '30 s');
      expect(CameraStatus.formatShutterSpeed(0x00011F40), '1/8000 s');
    });
  });

  group('LiveViewPoller', () {
    test('coalesces frames to the latest (queue length 1)', () async {
      final jpegA = _jpeg(fill: 0xAA);
      final jpegB = _jpeg(fill: 0xBB);
      var call = 0;
      final poller = LiveViewPoller(
        fetchPayload: () async {
          call++;
          return _sonyFrame(call == 1 ? jpegA : jpegB);
        },
        interval: const Duration(milliseconds: 1),
      );
      final received = <Uint8List>[];
      final sub = poller.frames.listen((frame) => received.add(frame.jpeg));
      poller.start();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      await poller.dispose();
      await sub.cancel();
      expect(poller.frameCount, greaterThanOrEqualTo(2));
      expect(poller.pendingCount, 0);
      expect(received, isNotEmpty);
      expect(received.last, jpegB);
    });

    test('stops after maxConsecutiveErrors and exposes lastError', () async {
      var call = 0;
      final poller = LiveViewPoller(
        fetchPayload: () async {
          call++;
          throw ProtocolFormatException('no frame');
        },
        interval: const Duration(milliseconds: 1),
        maxConsecutiveErrors: 3,
      );
      final errors = <String>[];
      poller.start();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await poller.dispose();
      expect(call, 3);
      expect(poller.isRunning, isFalse);
      expect(poller.consecutiveErrors, 3);
      expect(poller.lastError, isA<ProtocolFormatException>());
      expect(errors, isEmpty);
    });

    test('respects the minimum interval between polls', () async {
      final timestamps = <DateTime>[];
      final poller = LiveViewPoller(
        fetchPayload: () async {
          timestamps.add(DateTime.now());
          return _sonyFrame(_jpeg());
        },
        interval: const Duration(milliseconds: 33),
      );
      poller.start();
      await Future<void>.delayed(const Duration(milliseconds: 140));
      await poller.dispose();
      expect(timestamps.length, greaterThanOrEqualTo(2));
      expect(
        timestamps[1].difference(timestamps[0]),
        greaterThanOrEqualTo(const Duration(milliseconds: 30)),
      );
    });

    test('shouldFetch gate skips requests without consuming error budget',
        () async {
      var allowed = false;
      var call = 0;
      final poller = LiveViewPoller(
        fetchPayload: () async {
          call++;
          return _sonyFrame(_jpeg());
        },
        shouldFetch: () => allowed,
        interval: const Duration(milliseconds: 1),
        maxConsecutiveErrors: 2,
      );
      poller.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(call, 0);
      expect(poller.consecutiveErrors, 0);
      allowed = true;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await poller.dispose();
      expect(call, greaterThanOrEqualTo(1));
      expect(poller.consecutiveErrors, 0);
    });

    test('transient errors back off without consuming the error budget',
        () async {
      var call = 0;
      final poller = LiveViewPoller(
        fetchPayload: () async {
          call++;
          if (call <= 2) throw ProtocolFormatException('camera busy');
          return _sonyFrame(_jpeg());
        },
        isTransientError: (e) => e is ProtocolFormatException,
        interval: const Duration(milliseconds: 1),
        transientBackoff: const Duration(milliseconds: 5),
        maxConsecutiveErrors: 2,
      );
      poller.start();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(poller.isRunning, isTrue);
      expect(poller.consecutiveErrors, 0);
      expect(poller.frameCount, greaterThanOrEqualTo(1));
      await poller.dispose();
      expect(call, greaterThanOrEqualTo(3));
    });

    test('stop then start does not spawn a second concurrent loop', () async {
      var inFlight = 0;
      var maxConcurrent = 0;
      final poller = LiveViewPoller(
        fetchPayload: () async {
          inFlight++;
          if (inFlight > maxConcurrent) maxConcurrent = inFlight;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          inFlight--;
          return _sonyFrame(_jpeg());
        },
        interval: const Duration(milliseconds: 1),
      );
      poller.start();
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await poller.stop();
      poller.start();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(maxConcurrent, 1);
      await poller.dispose();
    });
  });

  group('CameraSession.getObject', () {
    test('fetches LiveView payload via GetObject(0x1009)', () async {
      final jpeg = _jpeg();
      final camera = FakeCamera(
        objectPayloads: <int, Uint8List>{
          liveViewObjectHandle: _sonyFrame(jpeg),
        },
      );
      final session = CameraSession(
        openCommand: camera.newCommandTransport,
        openEvent: camera.newEventTransport,
        fetchDeviceInfo: false,
        fetchProperties: false,
      );
      await session.connect();
      final result = await session.getObject(liveViewObjectHandle);
      expect(result.isOk, isTrue);
      expect(extractLiveViewJpeg(result.data), jpeg);
      await session.close();
    });
  });
}
