import 'dart:async';

import 'package:camera_platform/camera_platform.dart';
import 'package:flutter/foundation.dart';
import 'package:protocol/protocol.dart';

import '../services/camera_discovery.dart';
import '../services/guid_store.dart';
import '../services/wifi_password_store.dart';
import 'network_bridge.dart';

/// High-level connection phase shown in the UI.
enum ConnectionPhase {
  idle,
  preparing,
  discovering,
  connecting,
  connected,
  failed,
}

/// Outcome of a Wi-Fi join attempt.
///
/// [authFailed] is the signal the UI uses to ask for a fresh password without
/// making the user judge the failure: it is set when the native side saw a
/// confirmed authentication error, or when the same SSID failed twice in a row
/// (the fallback for ROMs that never report the error).
class WifiJoinResult {
  const WifiJoinResult({
    required this.ok,
    this.reason,
    this.detail,
    this.authFailed = false,
    this.passwordNeedsReview = false,
    this.attempts = 0,
    this.cancelled = false,
  });

  final bool ok;
  final WifiJoinFailure? reason;
  final String? detail;

  /// The remembered password is wrong (confirmed) or has to be re-entered.
  final bool authFailed;

  /// The join failed repeatedly but the password was **not** proven wrong:
  /// the UI should ask again with the stored password prefilled, and the
  /// stored password must not be deleted.
  final bool passwordNeedsReview;

  /// Consecutive failed joins for this SSID.
  final int attempts;

  /// The user dismissed Android's "connect to this network?" sheet before the
  /// join started.
  ///
  /// The sheet lives in the Settings app, so the app cannot know about the
  /// dismissal directly; it is detected when the app returns to the
  /// foreground without the camera hotspot. The join then ends immediately
  /// instead of waiting for the 60 s deadline. A cancellation is **not** a
  /// password problem: the stored password is kept.
  final bool cancelled;
}

/// Runs a handshake probe against a resolved endpoint. Injectable for tests.
typedef ProbeRunner = Future<ProbeReport> Function(
  String host,
  int port,
  GuidStore guidStore,
);

/// Default [ProbeRunner] using the protocol package's [HandshakeProbe] over
/// `SocketTransport`. Never runs the real-device diagnostic experiments.
Future<ProbeReport> socketProbeRunner(
  String host,
  int port,
  GuidStore guidStore,
) {
  return HandshakeProbe(
    openCommand: () => SocketTransport(host, port),
    openEvent: () => SocketTransport(host, port),
    friendlyName: '50ni-image',
    guidStore: guidStore,
    timeout: const Duration(seconds: 5),
    runExperiments: false,
  ).run();
}

/// Coordinates M2 connection experience: permissions, network binding,
/// discovery, handshake and (M2-5) reconnect with exponential backoff.
///
/// All side effects are injected so the state machine can be unit-tested
/// offline without a platform channel or camera hardware.
class ConnectionController extends ChangeNotifier {
  ConnectionController({
    NetworkBridge? bridge,
    CameraDiscovery? discovery,
    GuidStore? guidStore,
    ProbeRunner? probeRunner,
    WifiPasswordStore? passwordStore,
    Stream<String>? externalNetworkEvents,
    this.backoffBase = const Duration(seconds: 1),
    this.backoffMax = const Duration(seconds: 30),
    this.linkReadyAttempts = 3,
    this.linkReadyDelay = const Duration(milliseconds: 700),
    this.joinCancelGrace = const Duration(seconds: 6),
  })  : bridge = bridge ?? const CameraPlatformBridge(),
        discovery = discovery ?? CameraDiscovery(),
        guidStore = guidStore ?? const CameraPlatformGuidStore(),
        passwordStore = passwordStore ?? const CameraPlatformWifiPasswordStore(),
        probeRunner = probeRunner ?? socketProbeRunner,
        externalNetworkEvents = externalNetworkEvents ??
            (bridge ?? const CameraPlatformBridge()).onNetworkEvent {
    _eventSub = this.externalNetworkEvents.listen(_onNetworkEvent);
  }

  final NetworkBridge bridge;
  final CameraDiscovery discovery;
  final GuidStore guidStore;
  final WifiPasswordStore passwordStore;
  final ProbeRunner probeRunner;
  final Stream<String> externalNetworkEvents;
  final Duration backoffBase;
  final Duration backoffMax;

  /// How many times the discovery is retried while the freshly joined link
  /// settles, and how long to wait between two attempts.
  final int linkReadyAttempts;
  final Duration linkReadyDelay;

  /// How long the app waits after the system approval sheet was dismissed
  /// before it gives up on the join.
  ///
  /// The sheet runs in the Settings app: when it closes we are back in the
  /// foreground, but the camera hotspot may still need a moment to associate.
  /// This grace period covers that association delay.
  final Duration joinCancelGrace;

  /// SSID of the join currently in flight, or null when idle.
  String? _joiningSsid;

  /// Completed when the user dismissed the system approval sheet.
  Completer<void>? _joinCancel;

  /// Timer that checks whether a dismissed sheet really ended the join.
  Timer? _joinCancelTimer;

  StreamSubscription<String>? _eventSub;
  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;

  /// Consecutive failed joins per SSID. The second failure in a row is
  /// treated as a wrong password when the ROM never confirms the reason.
  final Map<String, int> _joinFailures = <String, int>{};

  /// The endpoint of the last handshake, kept across a network drop so the
  /// reconnect can retry it.
  DiscoveredCamera? _lastEndpoint;

  ConnectionPhase phase = ConnectionPhase.idle;
  List<DiscoveredCamera> endpoints = <DiscoveredCamera>[];
  ProbeReport? report;
  DiscoveredCamera? selected;
  String? message;
  bool permissionGranted = false;
  bool networkBound = false;

  /// Camera-like hotspots found by the last [scanWifi] (best first).
  List<WifiNetworkInfo> cameraWifiNetworks = <WifiNetworkInfo>[];

  /// All visible SSIDs from the last [scanWifi].
  List<WifiNetworkInfo> visibleWifiNetworks = <WifiNetworkInfo>[];

  /// User-facing status / failure hint from [scanWifi].
  String? wifiScanMessage;
  bool wifiScanBusy = false;

  /// Why the last [joinWifi] attempt failed, so the UI can ask for a password
  /// again instead of telling the user to turn on an already-on hotspot.
  WifiJoinFailure? lastWifiJoinFailure;

  /// Whether the last join failed with a confirmed wrong password, so the UI
  /// asks for a fresh one right away.
  bool lastJoinAuthFailed = false;

  /// Whether the last join failed repeatedly without proving the password
  /// wrong: the UI asks again but keeps (and prefills) the stored password.
  bool lastJoinPasswordNeedsReview = false;

  /// Native diagnostic facts from the last join attempt (`saved` /
  /// `suggestion` / `visible` / `current`); surfaced because the test ROM
  /// drops third-party `Log.d` output.
  String? wifiJoinDetail;

  /// The hotspot the user picked in the list. Selecting a hotspot does not
  /// connect it: the unified "连接" button does.
  String? selectedWifiSsid;

  /// The camera hotspot this app knows about (last picked, joined or scanned).
  String? cameraSsid;

  /// Set when a join needs a password the app does not have yet. The UI
  /// watches this and opens the password dialog.
  String? pendingPasswordSsid;

  bool get isBusy =>
      phase == ConnectionPhase.preparing ||
      phase == ConnectionPhase.discovering ||
      phase == ConnectionPhase.connecting;

  /// Manual alias the user entered on the phone for this camera (future
  /// feature; V1 is always null). Unrelated to the camera's DeviceInfo.model.
  String? cameraDisplayName;

  /// Green lamp condition: the PTP handshake with the camera completed.
  /// Joining the camera hotspot alone is not enough.
  bool get isCameraConnected => phase == ConnectionPhase.connected;

  /// Label shown next to the "50ni" logo (Chinese source, pass through tr()).
  /// Priority: manual alias > remembered/current camera Wi-Fi SSID > 未连接.
  String get connectionLabel {
    if (isBusy) return '连接中…';
    if (!isCameraConnected) return '未连接';
    final alias = cameraDisplayName?.trim();
    if (alias != null && alias.isNotEmpty) return alias;
    final ssid = cameraSsid;
    if (ssid != null && ssid.isNotEmpty) return ssid;
    return '相机已连接';
  }

  /// One-tap "switch Wi-Fi back to the last remembered camera hotspot".
  ///
  /// Skips SSDP discovery and Wi-Fi scanning: goes straight to the remembered
  /// camera SSID and its saved password, then waits for the link and completes
  /// the PTP handshake. D40's sheet-dismissal cancellation is inherited from
  /// [joinWifi].
  Future<void> reconnectLastCamera() async {
    if (isBusy || wifiScanBusy) return;
    final prepared = await prepare();
    if (!prepared) return;
    final ssid = await _rememberedCameraSsid();
    if (ssid == null) {
      _setPhase(
        ConnectionPhase.idle,
        message: '尚未记住相机 Wi-Fi，请先在「相机」连接设置页连接一次',
      );
      return;
    }
    final saved = await readWifiPassword(ssid);
    cameraSsid = ssid;
    final result = await joinWifi(
      ssid,
      password: saved == null || saved.isEmpty ? null : saved,
    );
    if (!result.ok) {
      if (result.authFailed) pendingPasswordSsid = ssid;
      return;
    }
    await discoverAfterJoin();
  }

  /// Step 1: check/request permissions, bind the process to the current Wi-Fi
  /// and acquire MulticastLock for SSDP. Returns false when permission is
  /// denied (caller can still fall back to manual IP).
  Future<bool> prepare() async {
    if (isBusy) return false;
    _setPhase(ConnectionPhase.preparing, message: '准备网络…');
    try {
      permissionGranted = await bridge.hasNetworkPermissions();
      if (!permissionGranted) {
        permissionGranted = await bridge.requestNetworkPermissions();
      }
      if (!permissionGranted) {
        _setPhase(ConnectionPhase.failed, message: '权限被拒绝，可手动连接相机 Wi-Fi 后重试');
        return false;
      }
      networkBound = await bridge.bindCurrentWifiNetwork();
      await bridge.acquireMulticastLock();
      _setPhase(ConnectionPhase.idle,
          message: networkBound ? '已绑定相机网络' : '未检测到 Wi-Fi，请手动连接相机热点');
      return true;
    } catch (e) {
      _setPhase(ConnectionPhase.failed, message: '网络准备失败：$e');
      return false;
    }
  }

  /// Asks Android to join [ssid] with optional WPA2 [password], then binds.
  ///
  /// The password is remembered as soon as it is known ("input is saved"), so
  /// a cancelled system sheet or a timeout never loses it. It is only cleared
  /// when the failure is a confirmed authentication error, or when the same
  /// SSID failed twice in a row — the only cases where the password can be
  /// proven (or safely assumed) wrong.
  Future<WifiJoinResult> joinWifi(String ssid, {String? password}) async {
    if (isBusy) {
      return const WifiJoinResult(ok: false, reason: WifiJoinFailure.busy);
    }
    lastWifiJoinFailure = null;
    lastJoinAuthFailed = false;
    lastJoinPasswordNeedsReview = false;
    wifiJoinDetail = null;
    cameraSsid = ssid;
    _setPhase(
      ConnectionPhase.preparing,
      message: '连接 Wi-Fi「$ssid」…（请在弹出的系统确认框中确认；'
          '提示找不到设备时请先让相机开机）',
    );
    final cancel = Completer<void>();
    _joiningSsid = ssid;
    _joinCancel = cancel;
    try {
      if (password != null) {
        // 输入即保存：确认框被取消或超时时密码也不会丢。
        await passwordStore.save(ssid, password);
      }
      // 系统确认框跑在别的 App 里：用户把它关掉时我们回到前台，
      // [onAppResumed] 会点亮 [cancel]。两条 future 赛跑——用户不确认就
      // 立刻收场，不必空等满 60 s 的连接截止时间（原生的请求仍会按时
      // 释放，不留副作用）。
      final outcome = await Future.any<CameraNetworkJoinOutcome?>([
        bridge.requestCameraNetwork(ssid: ssid, password: password),
        cancel.future.then<CameraNetworkJoinOutcome?>((_) => null),
      ]);
      if (outcome == null) {
        _setPhase(
          ConnectionPhase.idle,
          message: '已关闭系统确认框，未开始连接相机热点：请重新点「连接」',
        );
        return const WifiJoinResult(ok: false, cancelled: true);
      }
      networkBound = outcome.ok;
      lastWifiJoinFailure = outcome.ok ? null : outcome.reason;
      wifiJoinDetail = outcome.detail;
      if (outcome.ok) {
        _joinFailures.remove(ssid);
        if (password == null && await passwordStore.read(ssid) == null) {
          // 开放网络：显式记住空密码，下次不必再问。
          await passwordStore.save(ssid, '');
        }
        _setPhase(ConnectionPhase.idle, message: '已连接相机 Wi-Fi');
        return WifiJoinResult(
          ok: true,
          detail: outcome.detail,
          attempts: outcome.attempts,
        );
      }
      // 两套失败计数（原生侧 / Dart 侧）取最大值，避免任一侧被重置后丢失历史。
      final attempts = outcome.attempts > (_joinFailures[ssid] ?? 0) + 1
          ? outcome.attempts
          : (_joinFailures[ssid] ?? 0) + 1;
      _joinFailures[ssid] = attempts;

      var reason = outcome.reason;
      if (reason == WifiJoinFailure.hotspotMissing &&
          _wasRecentlyVisible(ssid)) {
        // 原生的扫描缓存可能把热点刷掉了（相机热点信号弱时常见）。我们自己
        // 的扫描刚看到它，不要把用户引到「相机没开热点」的错误方向。
        reason = WifiJoinFailure.joinFailed;
      }

      final confirmedAuthError =
          outcome.authError || reason == WifiJoinFailure.authFailed;
      // 未确证的连续失败：不能断定密码错了，保留密码、让用户重新确认
      // （对话框预填旧密码）。只有「确证认证失败」才允许删密码。
      final repeatedFailure =
          !confirmedAuthError && attempts >= 2 && reason == WifiJoinFailure.joinFailed;
      if (confirmedAuthError) {
        await _clearPassword(ssid);
        _joinFailures.remove(ssid);
        lastJoinAuthFailed = true;
      } else if (repeatedFailure) {
        lastJoinPasswordNeedsReview = true;
      }
      _setPhase(
        ConnectionPhase.idle,
        message: _wifiJoinFailureMessage(
          ssid,
          reason,
          authFailed: confirmedAuthError,
          needsReview: repeatedFailure,
        ),
      );
      return WifiJoinResult(
        ok: false,
        reason: reason,
        detail: outcome.detail,
        authFailed: confirmedAuthError,
        passwordNeedsReview: repeatedFailure,
        attempts: attempts,
      );
    } catch (e) {
      _setPhase(ConnectionPhase.failed, message: '连接 Wi-Fi 失败：$e');
      return WifiJoinResult(
        ok: false,
        reason: WifiJoinFailure.timeout,
        detail: '$e',
      );
    } finally {
      _joiningSsid = null;
      _joinCancel = null;
      _joinCancelTimer?.cancel();
      _joinCancelTimer = null;
    }
  }

  /// Optional one-time fallback: opens the system Wi-Fi settings so the user
  /// can pick the hotspot once. Not part of the main specifier path and no
  /// longer reachable from the UI.
  Future<bool> registerWifiWithSystem(String ssid, {String? password}) =>
      bridge.openWifiAddNetworks(ssid: ssid, password: password);

  String _wifiJoinFailureMessage(
    String ssid,
    WifiJoinFailure? reason, {
    required bool authFailed,
    required bool needsReview,
  }) {
    // 原生诊断串（saved/visible/current/attempts…）不拼进状态条：那里只放
    // 一句可执行的话，诊断串另见 [wifiJoinDetail]。
    return switch (reason) {
      WifiJoinFailure.hotspotMissing =>
        '未检测到相机热点「$ssid」：请确认相机已开启「使用智能手机控制」并停在等待连接界面',
      WifiJoinFailure.authFailed =>
        '相机拒绝了密码：已清除旧密码，请重新输入相机屏幕上的密码',
      WifiJoinFailure.joinFailed when authFailed =>
        '相机拒绝了密码：已清除旧密码，请重新输入相机屏幕上的密码',
      WifiJoinFailure.joinFailed when needsReview =>
        '连续两次未能连上「$ssid」：请核对相机屏幕上的密码是否已变更，密码已保留',
      WifiJoinFailure.joinFailed =>
        '已检测到相机热点「$ssid」：请在弹出的系统确认框中点「连接」'
        '（提示找不到设备时请先让相机开机）',
      WifiJoinFailure.timeout =>
        '连接相机 Wi-Fi 超时：系统确认框未确认或相机无响应，请重新点「连接」并留意弹出的确认框（密码已保留）',
      _ => '连接相机 Wi-Fi 失败：请重试（密码已保留）',
    };
  }

  /// Camera hotspots from a scan, best first.
  ///
  /// Besides the Sony naming pattern (`DIRECT-<random>:<model>`) we also
  /// accept the access point we joined last time: the camera may rename its
  /// hotspot while the BSSID stays the same.
  Future<List<WifiNetworkInfo>> _rankCameraNetworks(
    List<WifiNetworkInfo> networks,
  ) async {
    final known = await _cameraBssid();
    final merged = <WifiNetworkInfo>[];
    if (known != null && known.isNotEmpty) {
      for (final network in networks) {
        if (network.bssid.isNotEmpty &&
            network.bssid.toUpperCase() == known.toUpperCase()) {
          merged.add(network);
        }
      }
    }
    for (final network in rankCameraWifiNetworks(networks)) {
      if (!merged.any((n) => n.ssid == network.ssid)) merged.add(network);
    }
    return merged;
  }

  /// BSSID of the camera access point seen during the last successful join.
  Future<String?> _cameraBssid() async {
    try {
      return await bridge.cameraBssid();
    } catch (_) {
      return null;
    }
  }

  /// The camera SSID to try when the scan did not list any hotspot.
  ///
  /// Prefers a Sony-looking name among the remembered SSIDs; falls back to the
  /// first one so a renamed hotspot still gets a chance.
  Future<String?> _rememberedCameraSsid() async {
    List<String> ssids;
    try {
      ssids = await bridge.listRememberedSsids();
    } catch (_) {
      return null;
    }
    if (ssids.isEmpty) return null;
    for (final ssid in ssids) {
      if (isSonyCameraSsid(ssid)) return ssid;
    }
    return ssids.first;
  }

  /// Whether our own last scan saw [ssid] (the native scan cache may drop it).
  bool _wasRecentlyVisible(String ssid) =>
      cameraWifiNetworks.any((network) => network.ssid == ssid) ||
      visibleWifiNetworks.any((network) => network.ssid == ssid);

  /// Remembered password for [ssid], or `null` when the user has not saved
  /// one. The native side migrates the abandoned legacy key on first read.
  Future<String?> readWifiPassword(String ssid) => passwordStore.read(ssid);

  /// Forgets a remembered password (e.g. from the "忘记相机密码" menu).
  ///
  /// The legacy `suggestion_*` keys are cleared as well, otherwise the next
  /// launch would migrate the old password back.
  Future<void> forgetWifiPassword(String ssid) => _clearPassword(ssid);

  /// Clears the stored password of [ssid], including the legacy keys when the
  /// store supports them.
  Future<void> _clearPassword(String ssid) async {
    final store = passwordStore;
    if (store is LegacyKeyAwareWifiPasswordStore) {
      await store.clearIncludingLegacy(ssid);
      return;
    }
    await store.clear(ssid);
  }

  /// Records the hotspot the user picked in the list. Picking a hotspot does
  /// not connect it; the unified "连接" button does.
  void selectWifi(String ssid) {
    selectedWifiSsid = ssid;
    cameraSsid = ssid;
    _notify();
  }

  /// Clears the "needs a password" marker once the UI has asked for it.
  void clearPendingPassword() {
    if (pendingPasswordSsid == null) return;
    pendingPasswordSsid = null;
    _notify();
  }

  /// Step 2: scan for reachable cameras on the bound link.
  Future<List<DiscoveredCamera>> discover() async {
    if (isBusy) return endpoints;
    _setPhase(ConnectionPhase.discovering, message: '发现相机…');
    try {
      endpoints = await discovery.discover();
      _setPhase(
        ConnectionPhase.idle,
        message: endpoints.isEmpty
            ? '未发现相机：请先连接相机热点，或点「连接」扫描热点'
            : '发现 ${endpoints.length} 台相机',
      );
      return endpoints;
    } catch (e) {
      _setPhase(ConnectionPhase.failed, message: '发现失败：$e');
      return <DiscoveredCamera>[];
    }
  }

  /// Scans visible Wi-Fi SSIDs and keeps Sony-camera-like hotspots
  /// (`DIRECT-xxxx:ILCE-7C` etc.) so the user can join one with a tap.
  ///
  /// Requests location permission when needed; failures are reported in
  /// [wifiScanMessage] instead of throwing.
  Future<void> scanWifi() async {
    if (wifiScanBusy || isBusy) return;
    wifiScanBusy = true;
    wifiScanMessage = null;
    cameraWifiNetworks = <WifiNetworkInfo>[];
    visibleWifiNetworks = <WifiNetworkInfo>[];
    _notify();
    try {
      var granted = await bridge.hasWifiScanPermissions();
      if (!granted) granted = await bridge.requestWifiScanPermissions();
      if (!granted) {
        wifiScanMessage = '未授予定位权限，无法扫描 Wi-Fi：可在系统设置授权后重试，或手动连接相机热点';
        return;
      }
      final outcome = await bridge.scanWifiNetworks();
      if (!outcome.ok) {
        wifiScanMessage = switch (outcome.error!) {
          WifiScanError.permissionDenied =>
            '未授予定位权限，无法扫描 Wi-Fi：可在系统设置授权后重试，或手动连接相机热点',
          WifiScanError.locationDisabled => '系统定位服务未开启：请打开手机定位后重试扫描 Wi-Fi',
          WifiScanError.wifiDisabled => '手机 Wi-Fi 未开启',
          WifiScanError.unavailable => 'Wi-Fi 扫描不可用：请手动连接相机热点，或用下方手动 IP',
        };
        return;
      }
      visibleWifiNetworks = outcome.networks;
      cameraWifiNetworks = await _rankCameraNetworks(outcome.networks);
      wifiScanMessage = cameraWifiNetworks.isNotEmpty
          ? '发现 ${cameraWifiNetworks.length} 个疑似相机热点'
          : '未发现索尼相机热点（可见 ${outcome.networks.length} 个 Wi-Fi）';
    } catch (e) {
      wifiScanMessage = 'Wi-Fi 扫描失败：$e';
    } finally {
      wifiScanBusy = false;
      _notify();
    }
  }

  /// The real one-tap flow: prepare → discover → (scan) → join the only camera
  /// hotspot → wait for the link → handshake.
  ///
  /// When exactly one camera hotspot is visible and its password is known the
  /// app joins it and completes the handshake without a second tap. With
  /// several hotspots the user picks one; without a known password the UI
  /// asks for it through [pendingPasswordSsid].
  Future<void> probeCamera() async {
    if (isBusy || wifiScanBusy) return;
    final prepared = await prepare();
    if (!prepared) return;
    final found = await discover();
    if (found.isNotEmpty) {
      await connect(found.first);
      return;
    }
    await scanWifi();
    var candidates = cameraWifiNetworks;
    if (candidates.isEmpty) {
      // 扫描缓存可能陈旧（真机见过十分钟没刷新的缓存），也可能这次扫描被系统
      // 限流。系统 specifier 自己会去找 AP，所以只要我们记得相机的 SSID，
      // 就直接发起连接，不必等扫描先看见它——这是「点两次才能发现相机」的
      // 关键修复：第一次点按就应当连上，而不是让用户再点一次。
      final remembered = await _rememberedCameraSsid();
      if (remembered != null) {
        candidates = <WifiNetworkInfo>[
          WifiNetworkInfo(ssid: remembered, rssi: -100),
        ];
      }
    }
    if (candidates.length == 1) {
      final ssid = candidates.first.ssid;
      cameraSsid = ssid;
      final saved = await readWifiPassword(ssid);
      if (saved == null) {
        pendingPasswordSsid = ssid;
        _setPhase(
          ConnectionPhase.idle,
          message: '发现相机热点「$ssid」，请输入密码后连接',
        );
        return;
      }
      final result =
          await joinWifi(ssid, password: saved.isEmpty ? null : saved);
      if (!result.ok) {
        if (result.authFailed) pendingPasswordSsid = ssid;
        return;
      }
      await discoverAfterJoin();
      return;
    }
    if (candidates.length > 1) {
      _setPhase(
        ConnectionPhase.idle,
        message: '发现 ${candidates.length} 个相机热点，请选择要连接的热点',
      );
      return;
    }
    if (message != null && message!.startsWith('未发现相机')) {
      _setPhase(
        ConnectionPhase.idle,
        message: '未发现相机：请确认相机已开启「使用智能手机控制」并停在等待连接界面，或点「指定 Wi-Fi」',
      );
    }
  }

  /// Waits for the freshly joined link to become usable and completes the
  /// handshake when a camera answers.
  ///
  /// The camera hotspot needs a moment before port 15740 accepts connections,
  /// so the discovery is retried a few times instead of probing once and
  /// reporting a false negative.
  Future<void> discoverAfterJoin() async {
    for (var attempt = 0; attempt < linkReadyAttempts; attempt++) {
      final found = await discover();
      if (found.isNotEmpty) {
        await connect(found.first);
        return;
      }
      if (attempt + 1 < linkReadyAttempts) {
        await Future<void>.delayed(linkReadyDelay);
      }
    }
    _setPhase(
      ConnectionPhase.idle,
      message: '已连接相机 Wi-Fi，但未发现相机：请稍候再点「连接」重试',
    );
  }

  /// Step 3: run a handshake probe against [endpoint].
  Future<ProbeReport> connect(DiscoveredCamera endpoint) async {
    _cancelReconnect();
    selected = endpoint;
    _lastEndpoint = endpoint;
    _setPhase(ConnectionPhase.connecting, message: '连接 ${endpoint.address}…');
    try {
      final result = await probeRunner(endpoint.host, endpoint.port, guidStore);
      report = result;
      _reconnectAttempt = 0;
      _setPhase(
        result.ok ? ConnectionPhase.connected : ConnectionPhase.failed,
        message: result.ok ? '握手成功' : '握手失败（${result.stage ?? '?'}）',
      );
      return result;
    } catch (e) {
      final failure = ProbeReport(ok: false, logs: <String>['探测异常：$e']);
      report = failure;
      _setPhase(ConnectionPhase.failed, message: '探测异常：$e');
      return failure;
    }
  }

  /// Convenience for a manually entered host/port.
  Future<ProbeReport> connectManual(String host, int port) {
    return connect(DiscoveredCamera(
      host: host.trim(),
      port: port,
      source: DiscoverySource.manual,
    ));
  }

  /// M2-5: a Wi-Fi `available` event triggers exponential-backoff reconnect
  /// only when a previous endpoint was selected and we are not connected.
  void _onNetworkEvent(String type) {
    if (type == 'camera_ready') {
      // 原生侧的重抢路径没有 Dart 回调，成功结果会被丢弃；这里补一次
      // 「发现 → 握手」，否则「其实连上了」界面却停在「未能连上」。
      if (isBusy || phase == ConnectionPhase.connected) return;
      unawaited(discoverAfterJoin());
      return;
    }
    if (type == 'reacquire_exhausted') {
      // 原生分级恢复已用尽：它已经把用户带到系统 WLAN 设置页，这里只给
      // 一句可执行的话，不再弹确认框、也不做无效重抢。
      if (phase != ConnectionPhase.connected) {
        _setPhase(
          ConnectionPhase.failed,
          message: '已尝试自动恢复连接：请在系统 WLAN 设置里选择相机热点',
        );
      }
      return;
    }
    if (type == 'lost') {
      if (phase == ConnectionPhase.connected ||
          phase == ConnectionPhase.connecting) {
        _setPhase(ConnectionPhase.failed, message: '相机网络已断开');
      }
      // 掉线后残留的地址不再代表当前链路：清掉，避免显示旧地址。
      _clearStaleEndpoints();
      return;
    }
    if (type != 'available') return;
    if (_lastEndpoint == null ||
        phase == ConnectionPhase.connected ||
        isBusy) {
      return;
    }
    _scheduleReconnect();
  }

  /// Called when the app returns to the foreground (M2-5 lifecycle hook).
  void onAppResumed() {
    if (phase == ConnectionPhase.connected) return;
    // 系统确认框被关掉时我们也是「回前台」：连接多半根本没开始，
    // 不必空等满 60 s 的截止时间。
    _scheduleJoinCancelCheck();
    // 回前台可能紧跟一次切网：清掉残留地址，不要拿旧地址做一次失败握手。
    _clearStaleEndpoints();
    if (_lastEndpoint == null || isBusy) {
      return;
    }
    _scheduleReconnect();
  }

  /// Ends a join whose system approval sheet was dismissed without
  /// connecting.
  ///
  /// Android's "connect to this network?" sheet runs in the Settings app, so
  /// closing it brings us back to the foreground. If the phone still is not
  /// on the camera hotspot one grace period later, the user did not confirm
  /// — stop waiting instead of freezing the UI for the whole deadline.
  void _scheduleJoinCancelCheck() {
    if (_joiningSsid == null) return;
    _joinCancelTimer?.cancel();
    _joinCancelTimer = Timer(joinCancelGrace, () async {
      _joinCancelTimer = null;
      if (_joiningSsid == null) return;
      // 已经连上（或读不到当前 SSID）：继续等原生结果。
      if (await _isOnCameraHotspot()) return;
      final cancel = _joinCancel;
      if (cancel != null && !cancel.isCompleted) cancel.complete();
    });
  }

  void _scheduleReconnect() {
    if (_reconnectTimer != null) return;
    final exponent = _reconnectAttempt < 8 ? _reconnectAttempt : 8;
    final delay = Duration(
      milliseconds: (backoffBase.inMilliseconds * (1 << exponent))
          .clamp(0, backoffMax.inMilliseconds),
    );
    _reconnectAttempt++;
    _reconnectTimer = Timer(delay, () async {
      _reconnectTimer = null;
      final endpoint = _lastEndpoint;
      if (endpoint == null ||
          phase == ConnectionPhase.connected ||
          isBusy) {
        return;
      }
      if (!await _isOnCameraHotspot()) {
        // 手机已切回其它 Wi-Fi：此刻握手只会得到一个失败。
        return;
      }
      await bridge.bindCurrentWifiNetwork();
      await connect(endpoint);
    });
  }

  /// Whether the phone still sits on the camera hotspot.
  ///
  /// Returns true when the current SSID cannot be read (unknown) so a missing
  /// answer never blocks a legitimate reconnect.
  Future<bool> _isOnCameraHotspot() async {
    final String? current;
    try {
      current = await bridge.currentWifiSsid();
    } catch (_) {
      return true;
    }
    if (current == null || current.isEmpty) return true;
    final target = cameraSsid;
    if (target == null || target.isEmpty) return true;
    return current == target;
  }

  /// Drops endpoints that no longer describe the current link.
  void _clearStaleEndpoints() {
    if (endpoints.isEmpty && selected == null) return;
    endpoints = <DiscoveredCamera>[];
    selected = null;
    _notify();
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  void _setPhase(ConnectionPhase next, {String? message}) {
    phase = next;
    if (message != null) this.message = message;
    _notify();
  }

  void _notify() {
    if (!hasListeners) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _cancelReconnect();
    _joinCancelTimer?.cancel();
    _eventSub?.cancel();
    super.dispose();
  }
}
