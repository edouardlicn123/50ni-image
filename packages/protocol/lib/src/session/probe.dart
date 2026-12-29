import 'dart:typed_data';

import '../packet/packets.dart';
import '../session/camera_session.dart';
import '../session/handshake.dart';

/// A probe run that could not finish; [message] is user-presentable (zh).
class ProbeException implements Exception {
  ProbeException(this.message, {this.stage});

  final String message;
  final String? stage;

  @override
  String toString() => message;
}

/// Outcome of running [HandshakeProbe].
class ProbeReport {
  const ProbeReport({
    required this.ok,
    required this.logs,
    this.stage,
    this.cameraName,
    this.cameraGuidHex,
    this.connectionNumber,
    this.deviceModel,
    this.deviceVersion,
    this.propertyCount,
    this.writablePropertyCount,
  });

  /// True when the whole sequence (Init → event → session open → SDIO init)
  /// succeeded.
  final bool ok;

  /// Ordered human-readable log lines (Chinese, shown in the UI and logcat).
  final List<String> logs;

  /// Last stage reached / failed at, e.g. `InitCommandRequest`.
  final String? stage;
  final String? cameraName;
  final String? cameraGuidHex;
  final int? connectionNumber;

  /// From `GetDeviceInfo` when available.
  final String? deviceModel;
  final String? deviceVersion;

  /// From `SDIO_GetAllExtDevicePropInfo [0]` when available.
  final int? propertyCount;
  final int? writablePropertyCount;
}

/// Minimal live handshake probe (M1 milestone "探测屏"): runs [CameraSession]
/// end to end (handshake + SDIO init + optional GetDeviceInfo) and collects
/// diagnostic logs for the UI.
class HandshakeProbe {
  HandshakeProbe({
    required this.openCommand,
    required this.openEvent,
    this.guid,
    this.friendlyName = '50ni-image',
    this.timeout = const Duration(seconds: 5),
    this.fetchDeviceInfo = true,
    this.fetchProperties = true,
  });

  final TransportFactory openCommand;
  final TransportFactory openEvent;
  final List<int>? guid;
  final String friendlyName;
  final Duration timeout;
  final bool fetchDeviceInfo;
  final bool fetchProperties;

  final List<String> _logs = <String>[];

  void _log(String line) => _logs.add(line);

  Future<ProbeReport> run() async {
    _logs.clear();
    CameraSession? session;
    try {
      session = CameraSession(
        openCommand: openCommand,
        openEvent: openEvent,
        guid: guid == null ? null : Uint8List.fromList(guid!),
        friendlyName: friendlyName,
        timeout: timeout,
        fetchDeviceInfo: fetchDeviceInfo,
        fetchProperties: fetchProperties,
        onLog: _log,
      );
      final info = await session.connect();
      for (final property in info.properties.records) {
        _log('  ${property.describe()}');
      }
      _log('握手完成：Init 双通道 + OpenSession + SDIO_Connect 1/2 + '
          'GetExtDeviceInfo + SDIO_Connect 3 全部成功');
      return ProbeReport(
        ok: true,
        logs: List<String>.unmodifiable(_logs),
        stage: 'done',
        cameraName: info.cameraName,
        cameraGuidHex: guidToHex(info.ack.guid),
        connectionNumber: info.connectionNumber,
        deviceModel: info.deviceInfo?.model,
        deviceVersion: info.deviceInfo?.deviceVersion,
        propertyCount: info.properties.length,
        writablePropertyCount: info.properties.writableCount,
      );
    } on InitFailException {
      return ProbeReport(
        ok: false,
        logs: List<String>.unmodifiable(_logs),
        stage: 'InitFail',
      );
    } on SessionException catch (e) {
      _log('失败（${e.stage}）：${e.message}');
      return ProbeReport(
        ok: false,
        logs: List<String>.unmodifiable(_logs),
        stage: e.stage,
      );
    } catch (e) {
      _log('失败（$e）');
      return ProbeReport(
        ok: false,
        logs: List<String>.unmodifiable(_logs),
        stage: 'unknown',
      );
    } finally {
      await session?.close();
    }
  }
}
