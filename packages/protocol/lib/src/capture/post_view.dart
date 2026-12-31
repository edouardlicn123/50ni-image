import 'dart:math' as math;
import 'dart:typed_data';

import '../model/device_property_code.dart';
import '../packet/object_info.dart';
import '../sdio/property_codec.dart';
import '../session/camera_session.dart';
import '../transaction/transaction_engine.dart';
import 'capture_exception.dart';
import 'capture_session.dart';

/// Decoded `ShootingFileInfo (0xD215)` value.
///
/// Bit 15 (`0x8000`) is set once a finished shot is waiting to be read; bits
/// 0..14 hold how many files are waiting (RAW+JPEG counts as one shot that
/// yields two files). `0` means idle; a non-zero value without bit 15 means a
/// shot is still being processed.
class ShootingFileInfo {
  const ShootingFileInfo(this.raw);

  final int raw;

  static const int readyBit = 0x8000;
  static const int pendingMask = 0x7FFF;

  bool get isReady => (raw & readyBit) != 0;

  /// Number of files waiting in camera memory (valid when [isReady]).
  int get pendingCount => raw & pendingMask;

  /// A shot is in progress but not ready to read yet.
  bool get isProcessing => raw != 0 && !isReady;

  static ShootingFileInfo fromProperties(DevicePropertySet properties) =>
      ShootingFileInfo(
        properties.intValue(DevicePropCode.shootingFileInfo) ?? 0,
      );
}

/// Identity of the PostView object currently exposed at handle `0xFFFFC001`.
///
/// Used to tell a freshly shot preview apart from the previous one that may
/// still sit behind the same handle.
class PostViewIdentity {
  const PostViewIdentity({
    required this.filename,
    required this.size,
    required this.modificationDate,
  });

  final String filename;
  final int size;
  final String modificationDate;

  static PostViewIdentity of(PtpObjectInfo info) => PostViewIdentity(
        filename: info.filename,
        size: info.objectCompressedSize,
        modificationDate: info.modificationDate,
      );

  bool matches(PtpObjectInfo info) =>
      filename == info.filename &&
      size == info.objectCompressedSize &&
      modificationDate == info.modificationDate;

  @override
  String toString() => '$filename ($size B)';
}

/// A fetched PostView preview (`GetObjectInfo` + `GetPartialObject` on
/// `0xFFFFC001`).
class PostViewResult {
  const PostViewResult({
    required this.filename,
    required this.jpeg,
    required this.declaredBytes,
  });

  /// Filename reported by `GetObjectInfo (0xFFFFC001)` (e.g. `DSC01234.JPG`).
  final String filename;

  /// JPEG bytes of the preview.
  final Uint8List jpeg;

  /// `objectCompressedSize` reported by `GetObjectInfo (0xFFFFC001)`.
  final int declaredBytes;
}

class _InfoProbe {
  const _InfoProbe(this.info, this.error);

  final PtpObjectInfo? info;
  final String? error;
}

/// Fetches the newest PostView preview after a still capture (M4-4).
///
/// The A7C reports `GetObjectInfo(0xFFFFC001)` as `OK` with empty data while
/// no shot is waiting, and returns the real `ObjectInfo` once a shot has been
/// written. Polling that probe directly is more reliable than waiting for
/// `0xD215 ShootingFileInfo`, which is only read for diagnostics here.
class PostViewClient {
  PostViewClient(
    this.session, {
    this.pollInterval = const Duration(milliseconds: 100),
    this.chunkSize = 1024 * 1024,
    this.maxBytes = 4 * 1024 * 1024,
  })  : assert(chunkSize > 0),
        assert(maxBytes > 0);

  /// Special Sony handle for the latest shot's preview image.
  static const int postViewHandle = 0xFFFFC001;

  final CaptureSession session;
  final Duration pollInterval;

  /// `GetPartialObject` step; the A7C client commonly uses 1 MiB.
  ///
  /// A PostView JPEG is roughly 0.6–0.9 MB, so 1 MiB chunks mean a single
  /// round trip instead of two.
  final int chunkSize;

  /// Safety upper bound for one preview (a PostView JPEG is ~0.6–0.9 MB).
  final int maxBytes;

  /// Reads the identity of the PostView currently at `0xFFFFC001`, or `null`
  /// when the camera reports none (or the probe fails). Never throws.
  Future<PostViewIdentity?> snapshot({
    void Function(String line)? onLog,
  }) async {
    final probe = await _probe();
    final info = probe.info;
    if (info == null) {
      onLog?.call('拍前 PostView 快照：无（${probe.error ?? '尚无预览'}）');
      return null;
    }
    final identity = PostViewIdentity.of(info);
    onLog?.call('拍前 PostView 快照：$identity');
    return identity;
  }

  /// Polls `GetObjectInfo(0xFFFFC001)` until a preview different from [after]
  /// appears, then downloads it with chunked `GetPartialObject (0x101B)`.
  ///
  /// Pass [after] with the identity observed before the shutter press so a
  /// stale preview from an earlier shot is not returned.
  Future<PostViewResult> waitAndFetch({
    PostViewIdentity? after,
    Duration timeout = const Duration(seconds: 8),
    void Function(String line)? onLog,
  }) async {
    final deadline = DateTime.now().add(timeout);
    var lastNote = '尚未探测';
    bool? lastStale;
    CaptureException? lastDownloadError;
    var probes = 0;
    String? loggedNote;
    while (true) {
      probes++;
      final probe = await _probe();
      final info = probe.info;
      if (info != null) {
        if (after != null && after.matches(info)) {
          lastNote = '仍是旧预览 $after';
          lastStale = true;
        } else {
          onLog?.call(
            'PostView 探测 #$probes：新对象 ${PostViewIdentity.of(info)}',
          );
          try {
            final result = await _download(info, onLog: onLog);
          onLog?.call(
            'PostView 获取成功：${result.filename} '
            '${result.jpeg.length} 字节（探测 $probes 次）',
          );
          await _releaseHandle(onLog);
          return result;
          } on CaptureException catch (e) {
            lastDownloadError = e;
            lastNote = '下载失败：${e.message}';
            lastStale = null;
            onLog?.call('PostView 下载失败（第 $probes 次）：${e.message}');
          }
        }
      } else {
        lastNote = probe.error ?? '尚无预览';
        lastStale = null;
      }
      if (lastNote != loggedNote || probes == 1 || probes % 10 == 0) {
        onLog?.call('PostView 探测 #$probes：$lastNote');
        loggedNote = lastNote;
      }

      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) break;
      await Future<void>.delayed(
        remaining < pollInterval ? remaining : pollInterval,
      );
    }

    // Release any held temporary handle before giving up, so a later shot is
    // not blocked by a stale PostView object.
    await _releaseHandle(onLog);

    // One last property refresh so the error text shows the latest 0xD215.
    try {
      await session.refreshProperties(changesOnly: true);
    } catch (_) {
      // Diagnostics only; the timeout below is the real result.
    }
    final d215 = ShootingFileInfo.fromProperties(session.properties).raw;
    final d215Text = '0x${d215.toRadixString(16).padLeft(4, '0')}';
    final staleNote = lastStale == true ? '，相机仍上报旧预览' : '';
    onLog?.call(
      'PostView 超时：探测 $probes 次，0xD215=$d215Text，'
      'GetObjectInfo(0xFFFFC001)：$lastNote$staleNote',
    );
    throw CaptureException(
      '等待新拍预览(0xD215)',
      '等待超时（${timeout.inMilliseconds}ms，探测 $probes 次）：'
          '0xD215=$d215Text，GetObjectInfo(0xFFFFC001)：$lastNote$staleNote',
      code: lastDownloadError?.code,
      hint: '未取到新照片预览：请确认相机确实拍出了照片（有快门声，回放可见新图），'
          '拍摄格式为 JPEG 或 RAW+JPEG；若卡已满、相机在回放/菜单中或'
          '存储卡写入较慢，可稍后重试。',
    );
  }

  /// Probes `0xFFFFC001` once and downloads the preview when it differs
  /// from [after].
  ///
  /// Returns `null` when there is no new preview yet. Used to confirm a
  /// shot without waiting for the whole poll loop.
  Future<PostViewResult?> probeOnce({
    PostViewIdentity? after,
    void Function(String line)? onLog,
  }) async {
    final probe = await _probe();
    final info = probe.info;
    if (info == null) {
      onLog?.call('PostView 单次探测：无新预览（${probe.error ?? '尚无预览'}）');
      return null;
    }
    if (after != null && after.matches(info)) {
      onLog?.call('PostView 单次探测：仍是旧预览 $after');
      return null;
    }
    try {
      final result = await _download(info, onLog: onLog);
      onLog?.call(
        'PostView 获取成功：${result.filename} ${result.jpeg.length} 字节',
      );
      await _releaseHandle(onLog);
      return result;
    } on CaptureException catch (e) {
      onLog?.call('PostView 下载失败：${e.message}');
      return null;
    }
  }

  /// Releases the temporary PostView object handle via `SDIO_FreeObjectHandle
  /// (0x920C)`, matching the official app's PostViewStream. Never throws: a
  /// camera that has no preview held may answer with an error, which must not
  /// turn a successful capture into a failure.
  Future<void> _releaseHandle(void Function(String line)? onLog) async {
    try {
      final result = await session.freeObjectHandle();
      onLog?.call(
        result.isOk
            ? 'PostView 句柄已释放（0x920C）'
            : 'PostView 句柄释放被拒（0x920C）：'
                '${result.responseName}（0x${result.responseCode.toRadixString(16)}）',
      );
    } catch (e) {
      onLog?.call('PostView 句柄释放异常（0x920C）：$e');
    }
  }

  Future<_InfoProbe> _probe() async {
    try {
      final info = await session.getObjectInfo(postViewHandle);
      if (info.objectCompressedSize <= 0) {
        return const _InfoProbe(null, '相机返回空对象（大小为 0）');
      }
      return _InfoProbe(info, null);
    } on SessionException catch (e) {
      return _InfoProbe(null, e.toString());
    } on TransactionException catch (e) {
      return _InfoProbe(null, e.toString());
    }
  }

  Future<PostViewResult> _download(
    PtpObjectInfo info, {
    void Function(String line)? onLog,
  }) async {
    final size = info.objectCompressedSize;
    if (size <= 0) {
      throw CaptureException(
        'GetObjectInfo(0xFFFFC001)',
        '相机上报预览大小为 $size 字节（${info.filename}）',
        hint: '相机可能尚未生成预览图，请稍后重试。',
      );
    }
    if (size > maxBytes) {
      throw CaptureException(
        'GetObjectInfo(0xFFFFC001)',
        '预览 ${info.filename}（${info.formatName}）大小 $size 字节'
            '超过上限 $maxBytes 字节',
        hint: '相机可能设为 RAW 格式：预览可能不可用，可改为 JPEG 或 RAW+JPEG。',
      );
    }

    final builder = BytesBuilder(copy: false);
    final download = Stopwatch()..start();
    var offset = 0;
    while (offset < size) {
      final request = math.min(chunkSize, size - offset);
      final TransactionResult result;
      try {
        result = await session.getPartialObject(
          postViewHandle,
          offset,
          request,
        );
      } on TransactionException catch (e) {
        throw CaptureException(
          'GetPartialObject(0x101B)',
          '偏移 $offset 读取失败：${e.message}',
          code: e.code,
          hint: captureFailureHint(e.code, context: '新拍预览下载'),
        );
      } on SessionException catch (e) {
        throw CaptureException(
          'GetPartialObject(0x101B)',
          '偏移 $offset 读取失败：${e.message}',
          code: e.code,
          hint: captureFailureHint(e.code, context: '新拍预览下载'),
        );
      }
      if (!result.isOk) {
        throw CaptureException(
          'GetPartialObject(0x101B)',
          '偏移 $offset 被拒：${result.responseName}'
              '（0x${result.responseCode.toRadixString(16)}）',
          code: result.responseCode,
          hint: captureFailureHint(result.responseCode, context: '新拍预览下载'),
        );
      }
      if (result.data.isEmpty) {
        if (builder.isNotEmpty) {
          // Camera sometimes reports a declared size a byte or two larger
          // than the actual data; keep what was read.
          onLog?.call(
            'GetPartialObject 提前结束：已读 ${builder.length}/$size 字节',
          );
          break;
        }
        throw CaptureException(
          'GetPartialObject(0x101B)',
          '偏移 $offset 返回 0 字节（已读 0/$size）',
          hint: '相机可能还在写入预览，稍后重试。',
        );
      }
      builder.add(result.data);
      offset += result.data.length;
    }

    final bytes = builder.takeBytes();
    onLog?.call(
      'PostView 下载：${bytes.length} 字节，${download.elapsedMilliseconds} ms'
      '（${offset ~/ chunkSize + 1} 段）',
    );
    if (bytes.length < 2 || bytes[0] != 0xFF || bytes[1] != 0xD8) {
      throw CaptureException(
        'GetPartialObject(0x101B)',
        '预览不是 JPEG（${info.filename}，${info.formatName}，'
            '${bytes.length} 字节）',
        hint: '相机可能保存为 RAW 格式，或返回了其他对象；'
            '请改用 JPEG/RAW+JPEG 拍摄。',
      );
    }
    return PostViewResult(
      filename: info.filename,
      jpeg: bytes,
      declaredBytes: size,
    );
  }
}
