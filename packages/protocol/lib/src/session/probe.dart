import 'dart:typed_data';

import '../packet/packets.dart';
import '../session/camera_session.dart';
import '../session/diagnostics.dart';
import '../session/guid_store.dart';
import '../session/handshake.dart';
import '../session/pairing.dart';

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
    this.initiatorGuidMasked,
    this.guidCreated = false,
    this.guidance,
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

  /// Masked initiator GUID used for this run (persisted across app restarts
  /// when a [GuidStore] is supplied).
  final String? initiatorGuidMasked;

  /// True when this run created and persisted a new initiator GUID.
  final bool guidCreated;

  /// Pairing instructions when the camera answered `InitFail`.
  final PairingGuidance? guidance;

  /// Steps to show in the pairing guidance card, if any.
  List<String>? get pairingSteps => guidance?.steps;
}

/// Minimal live handshake probe (M1 milestone "探测屏"): runs the persisted
/// identity + [Pairing] / [CameraSession] flow end to end (handshake + SDIO
/// init + optional GetDeviceInfo/properties) and collects diagnostic logs.
class HandshakeProbe {
  HandshakeProbe({
    required this.openCommand,
    required this.openEvent,
    this.guid,
    this.guidStore,
    this.resetGuid = false,
    this.generator,
    this.friendlyName = '50ni-image',
    this.timeout = const Duration(seconds: 5),
    this.fetchDeviceInfo = true,
    this.fetchProperties = true,
    this.busyRetries = 1,
    this.retryDelay = const Duration(milliseconds: 200),
    this.runExperiments = false,
  });

  final TransportFactory openCommand;
  final TransportFactory openEvent;

  /// Explicit fixed GUID; bypasses [guidStore] (tests / diagnostics).
  final List<int>? guid;

  /// Persistence for the initiator GUID. When omitted an in-memory store is
  /// used (the app passes a platform-backed store).
  final GuidStore? guidStore;

  /// Generates and persists a brand-new GUID before connecting.
  final bool resetGuid;

  /// Injectable generator for deterministic tests.
  final GuidGenerator? generator;

  final String friendlyName;
  final Duration timeout;
  final bool fetchDeviceInfo;
  final bool fetchProperties;
  final int busyRetries;
  final Duration retryDelay;

  /// When true, runs [CameraDiagnostics.runAll] on the ready session after
  /// the normal handshake/properties (real-device B2 experiments).
  final bool runExperiments;

  final List<String> _logs = <String>[];

  void _log(String line) => _logs.add(line);

  Future<ProbeReport> run() async {
    _logs.clear();
    PairingConnection? connection;
    final store = guid != null
        ? MemoryGuidStore(Uint8List.fromList(guid!))
        : (guidStore ?? MemoryGuidStore());
    final pairing = Pairing(
      store: store,
      openCommand: openCommand,
      openEvent: openEvent,
      friendlyName: friendlyName,
      timeout: timeout,
      fetchDeviceInfo: fetchDeviceInfo,
      fetchProperties: fetchProperties,
      generator: generator,
      busyRetries: busyRetries,
      retryDelay: retryDelay,
      onLog: _log,
    );
    try {
      if (resetGuid) {
        await pairing.resetGuid();
      }
      connection = await pairing.connect();
      final info = connection.info;
      for (final property in info.properties.records) {
        _log('  ${property.describe()}');
      }
      _log('握手完成：Init 双通道 + OpenSession + SDIO_Connect 1/2 + '
          'GetExtDeviceInfo + SDIO_Connect 3 全部成功');
      if (runExperiments) {
        final diagnostics = CameraDiagnostics(connection.session, onLog: _log);
        await diagnostics.runAll();
      }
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
        initiatorGuidMasked: maskGuid(connection.guid),
        guidCreated: connection.guidCreated,
      );
    } on PairingRequiredException catch (e) {
      return ProbeReport(
        ok: false,
        logs: List<String>.unmodifiable(_logs),
        stage: 'InitFail',
        initiatorGuidMasked: maskGuid(e.guid),
        guidance: e.guidance,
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
      await connection?.close();
    }
  }
}
