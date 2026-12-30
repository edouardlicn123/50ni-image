import 'dart:math' as math;
import 'dart:typed_data';
import 'capture_session.dart';

import '../model/device_property_code.dart';
import '../packet/object_info.dart';
import '../sdio/property_codec.dart';
import '../session/camera_session.dart';
import '../transaction/transaction_engine.dart';
import 'capture_exception.dart';
import 'property_watcher.dart';

/// Decoded `ShootingFileInfo (0xD215)` value:
/// bit 15 = PostView ready, bits 0..14 = file ID.
class ShootingFileInfo {
  const ShootingFileInfo(this.raw);

  final int raw;

  static const int readyBit = 0x8000;
  static const int fileIdMask = 0x7FFF;

  bool get isReady => (raw & readyBit) != 0;

  int get fileId => raw & fileIdMask;

  static ShootingFileInfo fromProperties(DevicePropertySet properties) =>
      ShootingFileInfo(
        properties.intValue(DevicePropCode.shootingFileInfo) ?? 0,
      );
}

/// A fetched PostView preview (`GetObject 0xFFFFC001` via
/// `GetObjectInfo` + `GetPartialObject`).
class PostViewResult {
  const PostViewResult({
    required this.fileId,
    required this.jpeg,
    required this.declaredBytes,
  });

  /// File ID from `ShootingFileInfo` bits 0..14.
  final int fileId;

  /// JPEG bytes of the preview.
  final Uint8List jpeg;

  /// `objectCompressedSize` reported by `GetObjectInfo (0xFFFFC001)`.
  final int declaredBytes;
}

/// Fetches the newest PostView preview after a still capture (M4-4).
class PostViewClient {
  PostViewClient(
    this.session, {
    this.pollInterval = const Duration(milliseconds: 200),
    this.chunkSize = 512 * 1024,
    this.maxBytes = 4 * 1024 * 1024,
  })  : assert(chunkSize > 0),
        assert(maxBytes > 0);

  /// Special Sony handle for the latest shot's preview image.
  static const int postViewHandle = 0xFFFFC001;

  final CaptureSession session;
  final Duration pollInterval;

  /// `GetPartialObject` step; the A7C client commonly uses 512 KiB–1 MiB.
  final int chunkSize;

  /// Safety upper bound for one preview (a PostView JPEG is ~0.6–0.9 MB).
  final int maxBytes;

  /// Waits for `0xD215 ShootingFileInfo` to report a new ready file ID and
  /// downloads its preview.
  ///
  /// Pass [afterFileId] with the file ID observed before the shutter press so
  /// a stale ready flag from the previous shot is not mistaken for the new
  /// one. When `null`, any ready file ID is accepted.
  Future<PostViewResult> waitAndFetch({
    int? afterFileId,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final watcher = PropertyWatcher(session, pollInterval: pollInterval);
    final DevicePropertySet props;
    try {
      props = await watcher.waitFor(
        predicate: (properties) {
          final info = ShootingFileInfo.fromProperties(properties);
          return info.isReady &&
              (afterFileId == null || info.fileId != afterFileId);
        },
        timeout: timeout,
        stage: '等待新拍预览(0xD215)',
        timeoutHint: '未检测到新照片：确认相机已成功拍摄并写入存储卡，'
            '且相机未处于回放/菜单状态。',
      );
    } on CaptureException {
      rethrow;
    } on SessionException catch (e) {
      throw CaptureException(
        '等待新拍预览(0xD215)',
        e.message,
        code: e.code,
        hint: captureFailureHint(e.code, context: '新拍预览'),
      );
    }
    final info = ShootingFileInfo.fromProperties(props);
    return fetchPreview(info.fileId);
  }

  /// Downloads the preview for [fileId] using `GetObjectInfo (0xFFFFC001)` for
  /// the size followed by chunked `GetPartialObject (0x101B)` reads.
  Future<PostViewResult> fetchPreview(int fileId) async {
    final PtpObjectInfo info;
    try {
      info = await session.getObjectInfo(postViewHandle);
    } on SessionException catch (e) {
      throw CaptureException(
        'GetObjectInfo(0xFFFFC001)',
        e.message,
        code: e.code,
        hint: captureFailureHint(e.code, context: '新拍预览'),
      );
    } on TransactionException catch (e) {
      throw CaptureException(
        'GetObjectInfo(0xFFFFC001)',
        e.message,
        code: e.code,
        hint: captureFailureHint(e.code, context: '新拍预览'),
      );
    }

    final size = info.objectCompressedSize;
    if (size <= 0) {
      throw CaptureException(
        'GetObjectInfo(0xFFFFC001)',
        '相机上报预览大小为 $size 字节',
        hint: '相机可能尚未生成预览图，请稍后重试。',
      );
    }
    if (size > maxBytes) {
      throw CaptureException(
        'GetObjectInfo(0xFFFFC001)',
        '预览大小 $size 字节超过上限 $maxBytes 字节',
        hint: '可调大 maxBytes 或改用分片下载。',
      );
    }

    final builder = BytesBuilder(copy: false);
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
        throw CaptureException(
          'GetPartialObject(0x101B)',
          '偏移 $offset 返回 0 字节（已读 ${builder.length}/$size）',
          hint: '相机提前结束传输，请重新连接后重试。',
        );
      }
      builder.add(result.data);
      offset += result.data.length;
    }

    return PostViewResult(
      fileId: fileId,
      jpeg: builder.takeBytes(),
      declaredBytes: size,
    );
  }
}
