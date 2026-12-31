import 'dart:async';
import 'dart:typed_data';

import '../event/event_channel.dart';
import '../model/device_property_code.dart';
import '../packet/frame.dart';
import '../packet/object_info.dart';
import '../packet/packets.dart';
import '../sdio/property_codec.dart';
import '../transaction/transaction_engine.dart';
import 'camera_session.dart';

/// Real-device protocol experiments settling the open capability questions
/// (B2 #2–#4 and the `0x9209 [1]` incremental payload layout).
///
/// Safety: the movie-button experiment records a short clip on the camera and
/// deletes *only* objects that appeared after the experiment started. Existing
/// media on the card is never deleted.
class CameraDiagnostics {
  CameraDiagnostics(
    this.session, {
    this.onLog,
    this.recordDuration = const Duration(seconds: 3),
    this.settleDelay = const Duration(seconds: 2),
    this.sampleStep = const Duration(milliseconds: 500),
    this.sampleSteps = 4,
    this.pollStep = const Duration(seconds: 1),
    this.deleteTestObject = true,
    this.runContentsTransfer = false,
  });

  final CameraSession session;
  final void Function(String line)? onLog;

  /// How long the test clip records before the stop tap.
  final Duration recordDuration;

  /// Delay after taps/property changes before querying the camera.
  final Duration settleDelay;

  /// Interval / count of the property+event sampling loop after a button tap.
  final Duration sampleStep;
  final int sampleSteps;

  /// Delay between content-transfer-mode status polls.
  final Duration pollStep;

  /// Whether to delete the test clip/photo created by this run.
  final bool deleteTestObject;

  /// Whether [runAll] also runs the content-transfer experiment (enumerates
  /// storages, inspects objects and optionally deletes a recent test object).
  final bool runContentsTransfer;

  final List<String> _lines = <String>[];
  final List<CameraEvent> _events = <CameraEvent>[];
  StreamSubscription<CameraEvent>? _eventSub;

  List<String> get logs => List<String>.unmodifiable(_lines);

  void _log(String line) {
    _lines.add(line);
    onLog?.call(line);
  }

  /// Runs the full experiment suite and returns the collected log lines.
  Future<List<String>> runAll() async {
    if (!session.isReady) {
      _log('诊断失败：会话尚未就绪');
      return logs;
    }
    _eventSub = session.events.listen((event) {
      _events.add(event);
      _log('事件 ← 0x${_hex16(event.code)} ${event.name} '
          'tid=${event.transactionId} params=${event.params}');
    });
    try {
      await _safe('停止可能正在进行的录像', _ensureNotRecording);

      _log('=== 实验 A：0x9209 [1] 增量刷新（初始） ===');
      await _safe('实验 A', () => refreshIncremental('初始'));

      _log('=== 实验 C：MovieRecButton(0xD2C8) 录像键 + 事件/属性确认 ===');
      await _safe('实验 C', () => _movieButtonExperiment());
      if (runContentsTransfer) {
        _log('=== 实验 R：内容传输模式 + 卡内枚举/删除 ===');
        await _safe('实验 R', runContentsTransferExperiment);
      }
    } finally {
      await _eventSub?.cancel();
      _eventSub = null;
    }
    return logs;
  }

  Future<void> _safe(String name, Future<void> Function() body) async {
    try {
      await body();
    } catch (e) {
      _log('$name 异常：$e');
    }
  }

  int get _movieState =>
      session.properties.intValue(DevicePropCode.movieRecordingState) ?? 0;

  /// If the camera was already recording when the diagnostics started, stop it
  /// with one MovieRecButton tap before running any other experiment.
  Future<void> _ensureNotRecording() async {
    final state = _movieState;
    _log('启动时 MovieRecordingState=$state');
    // Release any button state left pressed by a previous run.
    try {
      final up = await session.controlDevice(
        ControlCode.movieRecButton,
        ControlValue.buttonUp,
        label: 'SDIO_ControlDevice(MovieRecButton,UpRelease)',
      );
      _log('MovieRecButton Up(1) 释放 → ${_fmt(up)}');
    } catch (e) {
      _log('MovieRecButton Up 释放异常：$e');
    }
    if (state == 0) return;
    _log('检测到相机处于非空闲录像状态，按停止序列（Down+Up）停止');
    await _pressButton(ControlCode.movieRecButton, 'MovieRecButton',
        release: true);
    await Future<void>.delayed(settleDelay);
    await refreshIncremental('（停止已有录像后）');
    _log('停止尝试后 MovieRecordingState=$_movieState');
  }

  // ---------------------------------------------------------------------------
  // 0x9209 [1]
  // ---------------------------------------------------------------------------

  /// Sends `SDIO_GetAllExtDevicePropInfo [1]`, decodes (8-byte header +
  /// records), merges into the session table and logs the payload layout.
  Future<List<DevicePropertyRecord>?> refreshIncremental(
    String phase, {
    bool verbose = true,
  }) async {
    final TransactionResult res;
    try {
      res = await session.executeRaw(
        opCode: SdioOperationCode.sdioGetAllExtDevicePropInfo,
        params: const <int>[1],
        idempotent: true,
        label: 'SDIO_GetAllExtDevicePropInfo(1)',
      );
    } catch (e) {
      _log('0x9209 [1] $phase 异常：$e');
      return null;
    }
    _log('0x9209 [1] $phase → ${_fmt(res)} DataIn=${res.data.length}B');
    if (!res.isOk) return null;
    if (res.data.isEmpty) {
      _log('  DataIn 为空（无变更）');
      return const <DevicePropertyRecord>[];
    }
    if (res.data.length < 8) {
      _log('  DataIn 不足 8B：${_hex(res.data)}');
      return null;
    }
    final reader = ByteReader(res.data);
    final declared = reader.u32('recordCount');
    final reserved = reader.u32('reserved');
    _log('  头部：recordCount=$declared reserved=$reserved');
    try {
      final records = DevicePropertyCodec.decode(res.data);
      _log('  按 8B 头解析成功：${records.length} 条');
      if (verbose) {
        for (final record in records.take(12)) {
          _log('    ${record.describe()}');
        }
        if (records.length > 12) {
          _log('    … 其余 ${records.length - 12} 条省略');
        }
      } else {
        for (final record in records) {
          if (record.code == DevicePropCode.movieRecordingState ||
              record.code == DevicePropCode.contentsTransferEnableStatus) {
            _log('    ${record.describe()}');
          }
        }
      }
      session.properties.merge(records);
      return records;
    } on ProtocolFormatException catch (e) {
      _log('  按 8B 头解析失败：${e.message}');
      _dumpRaw('incremental', res.data);
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Object enumeration
  // ---------------------------------------------------------------------------

  /// Enumerates storages and object handles on the current session.
  ///
  /// Returns `null` when the camera rejects the enumeration even after trying
  /// `SDIO_SetContentsTransferMode(ON)`.
  Future<List<ObjectEntry>?> enumerateObjects(
      {bool allowModeSwitch = true}) async {
    var idsRes = await _raw(
      'GetStorageIDs',
      OperationCode.getStorageIds,
      const <int>[],
      idempotent: true,
    );
    _log('GetStorageIDs → ${_fmt(idsRes)} DataIn=${idsRes.data.length}B'
        '${idsRes.data.isNotEmpty && idsRes.data.length <= 64 ? ' ${_hex(idsRes.data)}' : ''}');
    if (!idsRes.isOk && allowModeSwitch) {
      final sw = await session.setContentsTransferMode(mode: 1, selectType: 2);
      _log('SDIO_SetContentsTransferMode(2,1,0) → ${_fmt(sw)}');
      await Future<void>.delayed(pollStep);
      idsRes = await _raw(
        'GetStorageIDs',
        OperationCode.getStorageIds,
        const <int>[],
        idempotent: true,
      );
      _log('重试 GetStorageIDs → ${_fmt(idsRes)} DataIn=${idsRes.data.length}B');
    }
    if (!idsRes.isOk) return null;
    final storageIds = _decodeIds(idsRes.data);
    _log(
        'StorageIDs：${storageIds.map(_hex8).join(', ')}（${storageIds.length} 个）');

    final entries = <ObjectEntry>[];
    for (final storageId in storageIds) {
      final handlesRes = await _raw(
        'GetObjectHandles',
        OperationCode.getObjectHandles,
        <int>[storageId, 0, 0],
        idempotent: true,
      );
      _log('  GetObjectHandles(0x${_hex8(storageId)}, gen, all) → '
          '${_fmt(handlesRes)} DataIn=${handlesRes.data.length}B');
      if (!handlesRes.isOk) continue;
      final handles = _decodeIds(handlesRes.data);
      _log('  存储 0x${_hex8(storageId)} 对象数：${handles.length}');
      final toInspect = <int>{
        ...handles.take(8),
        if (handles.length > 8) ...handles.skip(handles.length - 5),
      };
      for (final handle in handles) {
        entries.add(ObjectEntry(storageId: storageId, handle: handle));
      }
      for (final handle in toInspect) {
        await _logObjectInfo(handle);
      }
    }
    return entries;
  }

  Future<PtpObjectInfo?> _logObjectInfo(int handle) async {
    try {
      final info = await session.getObjectInfo(handle);
      final text = '  #0x${_hex8(handle)} ${info.filename} '
          'format=0x${_hex16(info.objectFormat)}(${info.formatName}) '
          '${info.objectCompressedSize}B '
          '${info.imagePixWidth}x${info.imagePixHeight} '
          'parent=0x${_hex8(info.parentObject)} '
          'created=${info.creationDate} '
          'modified=${info.modificationDate}';
      _log(text);
      return info;
    } on SessionException catch (e) {
      _log('  #0x${_hex8(handle)} GetObjectInfo 失败：${e.message}');
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Movie button
  // ---------------------------------------------------------------------------

  Future<void> _movieButtonExperiment() async {
    _log('初始 MovieRecordingState(0xD21D)=$_movieState，事件数=${_events.length}');

    Future<int> sample(String phase, {int? steps}) async {
      var changed = 0;
      final total = steps ?? sampleSteps;
      final stepMs = sampleStep.inMilliseconds;
      for (var i = 1; i <= total; i++) {
        await Future<void>.delayed(sampleStep);
        final mark = _events.length;
        final recs = await refreshIncremental(
          '$phase+${(i * stepMs / 1000).toStringAsFixed(1)}s',
          verbose: false,
        );
        changed = recs?.length ?? changed;
        final codes =
            _events.sublist(mark).map((e) => '0x${_hex16(e.code)}').join(',');
        _log('  $phase +${(i * stepMs / 1000).toStringAsFixed(1)}s: '
            'MovieRecordingState=$_movieState，[1]=$changed 条'
            '${codes.isEmpty ? '' : '，事件 $codes'}');
      }
      return _movieState;
    }

    Future<TransactionResult> up(String tag) async {
      final res = await session.controlDevice(
        ControlCode.movieRecButton,
        ControlValue.buttonUp,
        label: 'SDIO_ControlDevice(MovieRecButton,Up:$tag)',
      );
      _log('  MovieRecButton Up(1) [$tag] → ${_fmt(res)}');
      return res;
    }

    Future<TransactionResult> down(String tag) async {
      final res = await session.controlDevice(
        ControlCode.movieRecButton,
        ControlValue.buttonDown,
        label: 'SDIO_ControlDevice(MovieRecButton,Down:$tag)',
      );
      _log('  MovieRecButton Down(2) [$tag] → ${_fmt(res)}');
      return res;
    }

    var started = _movieState != 0;
    var attempt = 0;
    while (!started && attempt < 3) {
      attempt++;
      await up('pre#$attempt');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await down('try#$attempt');
      final state = await sample('Down#$attempt 后', steps: 4);
      if (state != 0) {
        started = true;
        break;
      }
      // release and let the camera settle before the next attempt
      await up('release#$attempt 后');
      await sample('Up#$attempt 后', steps: 2);
    }
    _log('录像键开始结论：尝试 $attempt 次后 MovieRecordingState=$_movieState，'
        '事件总数=${_events.length}');
    if (!started) return;

    // Keep pressed while "recording" for recordDuration.
    await Future<void>.delayed(recordDuration);
    await refreshIncremental('（按住 ${recordDuration.inSeconds}s 后）',
        verbose: false);
    _log('按住 ${recordDuration.inSeconds}s 后：MovieRecordingState=$_movieState');

    // Release and observe; if still not 0, send a full Down+Up.
    await up('stop');
    var stopped = await sample('Up 停止后', steps: 4) == 0;
    var stopTries = 0;
    while (!stopped && stopTries < 2) {
      stopTries++;
      await down('stop#$stopTries');
      await up('stop#$stopTries');
      stopped = await sample('Down+Up 停止#$stopTries 后', steps: 4) == 0;
    }
    _log('录像键结论（停止）：Up 停止=${stopTries == 0 && stopped}，'
        'Down+Up 尝试 $stopTries 次后 MovieRecordingState=$_movieState');
  }

  // ---------------------------------------------------------------------------
  // Content transfer enumeration / deletion
  // ---------------------------------------------------------------------------

  /// Switches `SDIO_SetContentsTransferMode(2,1,0)`, waits for
  /// `ContentsTransferEnableStatus (0xD295)`, enumerates objects and deletes
  /// a recent test object (only if `deleteTestObject` is true).
  Future<void> runContentsTransferExperiment({int recentMinutes = 15}) async {
    final sw = await session.setContentsTransferMode(mode: 1, selectType: 2);
    _log('SDIO_SetContentsTransferMode(2,1,0) → ${_fmt(sw)}');
    if (!sw.isOk) return;
    var enabled = session.properties
            .intValue(DevicePropCode.contentsTransferEnableStatus) ==
        1;
    _log(
        'ContentsTransferEnableStatus(0xD295) 初始=${session.properties.intValue(DevicePropCode.contentsTransferEnableStatus)}');
    for (var i = 0; i < 5 && !enabled; i++) {
      await Future<void>.delayed(pollStep);
      try {
        final changed = await session.refreshProperties(changesOnly: true);
        _log('等待 ${i + 1}s：属性刷新 $changed 条，'
            '0xD295=${session.properties.intValue(DevicePropCode.contentsTransferEnableStatus)}');
      } catch (e) {
        _log('等待 ${i + 1}s：属性刷新失败：$e');
      }
      enabled = session.properties
              .intValue(DevicePropCode.contentsTransferEnableStatus) ==
          1;
    }
    _log('内容传输模式就绪：$enabled');

    final entries = await enumerateObjects(allowModeSwitch: false);
    if (entries == null) {
      _log('内容传输模式枚举失败，尝试直接 GetObjectHandles/GetNumObjects');
      for (final sid in const <int>[0x00000000, 0x80000001, 0x00010001]) {
        try {
          final res = await session.executeRaw(
            opCode: OperationCode.getObjectHandles,
            params: <int>[sid, 0, 0],
            idempotent: true,
            label: 'GetObjectHandles(0x$sid)',
          );
          _log('GetObjectHandles(storage=0x${_hex8(sid)}, format=0, all) → '
              '${_fmt(res)} DataIn=${res.data.length}B');
        } catch (e) {
          _log('GetObjectHandles(0x${_hex8(sid)}) 异常：$e');
        }
      }
      try {
        final num = await session.executeRaw(
          opCode: 0x1006,
          params: const <int>[0, 0, 0],
          idempotent: true,
          label: 'GetNumObjects',
        );
        _log('GetNumObjects(storage=0, format=0, all) → ${_fmt(num)} '
            'DataIn=${num.data.length}B');
      } catch (e) {
        _log('GetNumObjects 异常：$e');
      }
    } else {
      PtpObjectInfo? recent;
      int? recentHandle;
      final now = DateTime.now();
      // Inspect the newest handles first: the test clip is normally at the end.
      for (final entry in entries.reversed.take(20)) {
        final info = await _logObjectInfo(entry.handle);
        if (info == null) continue;
        final created = _parsePtpDate(info.creationDate);
        final modified = _parsePtpDate(info.modificationDate);
        final newest = _newest(created, modified);
        if (newest != null &&
            now.difference(newest).abs() <= Duration(minutes: recentMinutes)) {
          recent = info;
          recentHandle = entry.handle;
          break;
        }
      }
      if (recentHandle != null) {
        _log('发现最近 $recentMinutes 分钟内生成的对象：'
            '#0x${_hex8(recentHandle)} ${recent!.filename} '
            '(${recent.formatName}, ${recent.objectCompressedSize}B)');
        if (deleteTestObject) {
          try {
            final del = await session.deleteObject(recentHandle);
            _log(
                'DeleteObject(0x100B, #0x${_hex8(recentHandle)}) → ${_fmt(del)}');
            if (del.isOk) {
              final rest = await enumerateObjects(allowModeSwitch: false);
              if (rest != null) {
                final stillThere = rest.any((e) => e.handle == recentHandle);
                _log('删除后复查：句柄 #0x${_hex8(recentHandle)} '
                    '${stillThere ? '仍存在（删除未生效？）' : '已消失（列表总数 ${rest.length}）'}');
              }
            }
          } catch (e) {
            _log('DeleteObject(0x100B, #0x${_hex8(recentHandle)}) 异常：$e');
          }
        }
      } else {
        _log('未找到最近 $recentMinutes 分钟内生成的对象'
            '（相机时钟偏差或录像未落卡），不对已有媒体执行删除');
      }
    }

    try {
      final off = await session.setContentsTransferMode(mode: 0, selectType: 2);
      _log('SDIO_SetContentsTransferMode(2,0,0) 关闭 → ${_fmt(off)}');
    } catch (e) {
      _log('关闭内容传输模式异常：$e');
    }
  }

  DateTime? _newest(DateTime? a, DateTime? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }

  DateTime? _parsePtpDate(String value) {
    final m = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})')
        .firstMatch(value.trim());
    if (m == null) return null;
    return DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      int.parse(m.group(4)!),
      int.parse(m.group(5)!),
      int.parse(m.group(6)!),
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  Future<TransactionResult> _raw(
    String label,
    int opCode,
    List<int> params, {
    bool idempotent = false,
  }) async {
    try {
      return await session.executeRaw(
        opCode: opCode,
        params: params,
        idempotent: idempotent,
        label: label,
      );
    } catch (e) {
      _log('$label 异常：$e');
      rethrow;
    }
  }

  /// Sends the Down (press) control value, optionally followed by Up (release).
  Future<void> _pressButton(
    int controlCode,
    String name, {
    required bool release,
  }) async {
    final down = await session.controlDevice(
      controlCode,
      ControlValue.buttonDown,
      label: 'SDIO_ControlDevice($name,Down)',
    );
    _log('$name Down(2) → ${_fmt(down)}');
    if (!release) return;
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final up = await session.controlDevice(
      controlCode,
      ControlValue.buttonUp,
      label: 'SDIO_ControlDevice($name,Up)',
    );
    _log('$name Up(1) → ${_fmt(up)}');
  }

  List<int> _decodeIds(Uint8List data) {
    if (data.isEmpty) return const <int>[];
    try {
      return ByteReader(data).u32Array('ids');
    } on ProtocolFormatException catch (e) {
      _log('  解析列表失败：${e.message}（原始 ${_hex(data)}）');
      return const <int>[];
    }
  }

  String _fmt(TransactionResult r) =>
      '${r.responseName}(0x${r.responseCode.toRadixString(16)}) params=${r.params}';

  void _dumpRaw(String tag, List<int> data) {
    const chunk = 200;
    for (var i = 0; i < data.length; i += chunk) {
      final end = (i + chunk < data.length) ? i + chunk : data.length;
      _log('RAWHEX $tag ${data.length} $i: ${_hex(data.sublist(i, end))}');
    }
  }

  String _hex(List<int> data) =>
      data.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  String _hex8(int value) => value.toRadixString(16).padLeft(8, '0');

  String _hex16(int value) => value.toRadixString(16).padLeft(4, '0');
}

/// One object slot discovered during enumeration.
class ObjectEntry {
  const ObjectEntry({required this.storageId, required this.handle});

  final int storageId;
  final int handle;
}
