import 'dart:async';
import 'dart:typed_data';

import '../packet/packets.dart';
import 'camera_session.dart';
import 'guid_store.dart';
import 'handshake.dart';

/// Generates a fresh random 16-byte initiator GUID.
typedef GuidGenerator = Uint8List Function();

/// How the camera treats initiator GUIDs, read from `X_PTP_PairingNecessity`
/// in `dd.xml` (`docs/spec/02-handshake-and-initialization.md` §4).
enum PairingNecessity {
  unknown,
  necessary,
  unnecessary,
}

/// Parses the `X_PTP_PairingNecessity` field value.
PairingNecessity parsePairingNecessity(String? value) {
  switch (value?.trim().toLowerCase()) {
    case 'necessary':
      return PairingNecessity.necessary;
    case 'unnecessary':
      return PairingNecessity.unnecessary;
    default:
      return PairingNecessity.unknown;
  }
}

/// User-facing steps shown when the camera rejects the initiator GUID.
class PairingGuidance {
  const PairingGuidance({
    required this.title,
    required this.steps,
    required this.reason,
  });

  factory PairingGuidance.forInitFail(int reason) {
    switch (reason) {
      case 0:
        return const PairingGuidance(
          title: '相机要求配对确认',
          reason: 0,
          steps: <String>[
            '在相机上打开 MENU → 网络 → 使用智能手机控制 → 开，保持等待连接界面。',
            '若相机屏幕弹出「允许/确认」提示，选择允许。',
            '手机保持连接相机热点，返回本应用重试（会沿用同一个 GUID）。',
            '仍被拒绝时，在相机配对列表中删除旧的 50ni-image 记录后重试；'
                '必要时重置本机 GUID 再配对。',
          ],
        );
      case 1:
        return const PairingGuidance(
          title: '相机忙，暂时拒绝连接',
          reason: 1,
          steps: <String>[
            '确认相机没有正在拍摄、回放或传输文件。',
            '关闭其它正在连接相机的遥控应用或会话。',
            '稍等片刻后重试（会沿用同一个 GUID）。',
          ],
        );
      default:
        return PairingGuidance(
          title: '相机未接受本次握手',
          reason: reason,
          steps: const <String>[
            '确认相机「使用智能手机控制」已打开并处于等待连接状态。',
            '确认手机仍连接相机热点，再重试（会沿用同一个 GUID）。',
            '若仍失败，可在相机上重新进入「使用智能手机控制」后重试。',
          ],
        );
    }
  }

  final String title;
  final List<String> steps;

  /// `InitFail` reason code this guidance was built for.
  final int reason;

  List<String> toLogLines() => <String>[
        '配对引导：$title',
        for (var i = 0; i < steps.length; i++) '  ${i + 1}. ${steps[i]}',
      ];
}

/// The camera answered `InitCommandRequest` with `InitFail`.
///
/// The stored GUID is kept unchanged; after the user confirms pairing on the
/// camera, retry with the same GUID (do not rotate automatically).
class PairingRequiredException implements Exception {
  PairingRequiredException({
    required Uint8List guid,
    required this.reason,
    PairingGuidance? guidance,
  })  : guid = Uint8List.fromList(guid),
        guidance = guidance ?? PairingGuidance.forInitFail(reason);

  /// Initiator GUID that was offered to the camera.
  final Uint8List guid;

  /// `0` rejected initiator, `1` busy, `2` unspecified.
  final int reason;
  final PairingGuidance guidance;

  String get reasonName => initFailReasonName(reason);
  String get guidHex => guidToHex(guid);

  @override
  String toString() => '相机要求配对：InitFail reason=$reason ($reasonName)';
}

/// Result of loading the persistent GUID for one connection attempt.
class PairingIdentityResult {
  const PairingIdentityResult({required this.guid, required this.created});

  final Uint8List guid;

  /// True when this call generated and persisted a brand-new GUID.
  final bool created;
}

/// Owns the persistent initiator GUID: load-or-create, validate, reset.
///
/// A camera that requires pairing remembers clients by GUID, so the identity
/// must survive app restarts and reconnects; it is only rotated when the user
/// explicitly resets pairing ([reset]) or the stored value is corrupt.
class PairingIdentity {
  PairingIdentity(this.store, {GuidGenerator? generator})
      : _generator = generator ?? generateGuid;

  final GuidStore store;
  final GuidGenerator _generator;

  /// Reads the stored GUID; deletes and returns `null` when corrupt.
  Future<Uint8List?> readStored() async {
    final stored = await store.read();
    if (stored == null) return null;
    if (stored.length != guidLength) {
      await store.delete();
      return null;
    }
    return Uint8List.fromList(stored);
  }

  /// Returns the stored GUID, or generates and persists one on first use.
  Future<PairingIdentityResult> resolve() async {
    final existing = await readStored();
    if (existing != null) {
      return PairingIdentityResult(guid: existing, created: false);
    }
    final fresh = _generateValid();
    await store.write(fresh);
    return PairingIdentityResult(
        guid: Uint8List.fromList(fresh), created: true);
  }

  /// Generates and persists a new GUID (user-initiated pair reset).
  Future<Uint8List> reset() async {
    final fresh = _generateValid();
    await store.write(fresh);
    return Uint8List.fromList(fresh);
  }

  /// Forgets the stored GUID.
  Future<void> clear() => store.delete();

  Uint8List _generateValid() {
    final guid = _generator();
    if (guid.length != guidLength) {
      throw StateError(
        'GUID generator returned ${guid.length} bytes, expected $guidLength',
      );
    }
    return Uint8List.fromList(guid);
  }
}

/// A ready camera connection created by [Pairing].
class PairingConnection {
  PairingConnection({
    required this.session,
    required this.info,
    required Uint8List guid,
    required this.guidCreated,
  }) : guid = Uint8List.fromList(guid);

  final CameraSession session;
  final SessionInfo info;

  /// Initiator GUID used for this connection.
  final Uint8List guid;

  /// True when this connection generated and persisted the GUID.
  final bool guidCreated;

  String get guidHex => guidToHex(guid);

  /// Sends `CloseSession` (best effort) and closes the session.
  Future<void> close() => session.close();
}

/// Pairing flow (M1-6): persists the initiator GUID across connections and
/// implements the first-time pairing fallback when the camera returns
/// `InitFail`.
///
/// - A7C firmware 2.03 (`X_PTP_PairingNecessity=Unnecessary`) accepts a fresh
///   random GUID directly, so the first connection simply persists the GUID
///   for later reuse.
/// - Firmware that requires pairing (e.g. reference 2.02) rejects an unknown
///   GUID with `InitFail`: [connect] keeps the stored GUID, turns transient
///   errors (`reason=1/2`) into bounded retries, and otherwise throws
///   [PairingRequiredException] carrying [PairingGuidance] steps for the UI.
///   After the user confirms on the camera, calling [connect] again reuses the
///   same GUID.
class Pairing {
  Pairing({
    required GuidStore store,
    required this.openCommand,
    required this.openEvent,
    this.friendlyName = '50ni-image',
    this.timeout = const Duration(seconds: 5),
    this.mode = SessionMode.ptp,
    this.fetchDeviceInfo = true,
    this.fetchProperties = true,
    GuidGenerator? generator,
    this.busyRetries = 1,
    this.retryDelay = const Duration(milliseconds: 500),
    this.onLog,
  }) : identity = PairingIdentity(store, generator: generator);

  final TransportFactory openCommand;
  final TransportFactory openEvent;
  final String friendlyName;
  final Duration timeout;
  final SessionMode mode;
  final bool fetchDeviceInfo;
  final bool fetchProperties;

  /// How many times a `reason=1/2` (busy/unspecified) rejection is retried
  /// before surfacing [PairingRequiredException].
  final int busyRetries;
  final Duration retryDelay;
  final void Function(String line)? onLog;

  final PairingIdentity identity;

  /// Why the last [connect] needed (or skipped) pairing guidance; `null` when
  /// no guidance was produced yet.
  PairingGuidance? get lastGuidance => _lastGuidance;
  PairingGuidance? _lastGuidance;

  /// Resets the stored identity (user explicitly starts pairing over).
  Future<Uint8List> resetGuid() async {
    final fresh = await identity.reset();
    _log('已重置本机 GUID：${maskGuid(fresh)}');
    return fresh;
  }

  /// Loads (or creates and persists) the initiator GUID without connecting.
  Future<PairingIdentityResult> resolveIdentity() async {
    final result = await identity.resolve();
    _log('本机 GUID ${maskGuid(result.guid)}'
        '（${result.created ? '首次生成并已保存' : '已保存，复用'}）');
    return result;
  }

  /// Connects using the persisted GUID, with the pairing fallback described
  /// on [Pairing].
  ///
  /// Throws [PairingRequiredException] when the camera asks for pairing, or
  /// [SessionException] for any later failure.
  Future<PairingConnection> connect() async {
    final resolved = await resolveIdentity();
    final guid = resolved.guid;
    var attempt = 0;
    while (true) {
      final session = CameraSession(
        openCommand: openCommand,
        openEvent: openEvent,
        guid: guid,
        friendlyName: friendlyName,
        timeout: timeout,
        mode: mode,
        fetchDeviceInfo: fetchDeviceInfo,
        fetchProperties: fetchProperties,
        onLog: onLog,
      );
      try {
        final info = await session.connect();
        _lastGuidance = null;
        return PairingConnection(
          session: session,
          info: info,
          guid: guid,
          guidCreated: resolved.created,
        );
      } on InitFailException catch (e) {
        await session.close();
        final retryable = e.reason == 1 || e.reason == 2;
        if (retryable && attempt < busyRetries) {
          attempt++;
          _log('InitFail reason=${e.reason}（${e.reasonName}），'
              '${retryDelay.inMilliseconds}ms 后沿用同一 GUID 重试'
              '（$attempt/$busyRetries）');
          if (retryDelay > Duration.zero) {
            await Future<void>.delayed(retryDelay);
          }
          continue;
        }
        final guidance = PairingGuidance.forInitFail(e.reason);
        _lastGuidance = guidance;
        _log(
            '${PairingRequiredException(guid: guid, reason: e.reason, guidance: guidance)}'
            '（本机 GUID ${maskGuid(guid)} 保持不变）');
        for (final line in guidance.toLogLines()) {
          _log(line);
        }
        throw PairingRequiredException(
          guid: guid,
          reason: e.reason,
          guidance: guidance,
        );
      } on SessionException {
        await session.close();
        rethrow;
      }
    }
  }

  void _log(String line) {
    final sink = onLog;
    if (sink != null) sink(line);
  }
}
