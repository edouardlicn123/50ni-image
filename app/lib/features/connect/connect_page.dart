import 'package:flutter/material.dart';
import 'package:phonekit/phonekit.dart';
import 'package:protocol/protocol.dart';

import '../../data/connection_controller.dart';
import '../../services/camera_discovery.dart';
import '../liveview/live_view_page.dart';

/// M2 connection screen — the body of the "主页" destination of the app shell.
///
/// The screen is collapsed by default: a single tappable status bar shows the
/// current state, and tapping it reveals the operation area (probe / specify
/// Wi-Fi / live view, the hotspot list, the manual SSID form and the unified
/// "连接" button).
///
/// It renders no Scaffold of its own: the shell owns the only one, so a snack
/// bar always lands on the visible shell instead of a hidden tab.
class ConnectPage extends StatefulWidget {
  const ConnectPage({
    super.key,
    this.probeOnStart = true,
    this.controller,
  });

  /// When true, prepares the network and scans on first build.
  final bool probeOnStart;

  /// Injectable controller (tests). Defaults to a real M2 controller.
  final ConnectionController? controller;

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> with WidgetsBindingObserver {
  late final ConnectionController _controller;
  late final bool _ownsController;
  final TextEditingController _hostController =
      TextEditingController(text: kDirectCameraHost);
  final TextEditingController _ssidController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  /// Whether the operation area below the status bar is visible.
  bool _showDetails = false;

  /// Whether the "指定 Wi-Fi" form is expanded.
  bool _showWifiForm = false;

  /// Whether the hotspot list shows every visible SSID.
  bool _showAllWifi = false;

  /// Whether the manual IP entry is expanded.
  bool _showManual = false;

  bool _showLogs = false;

  /// Whether the "指定 Wi-Fi" password field shows the plain text.
  bool _showWifiPassword = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? ConnectionController();
    _controller.addListener(_onControllerChanged);
    if (widget.probeOnStart) {
      Future<void>.microtask(_prepareAndDiscover);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _controller.onAppResumed();
    }
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _prepareAndDiscover() async {
    await _controller.prepare();
    await _controller.discover();
  }

  Future<void> _connectTo(DiscoveredCamera endpoint) async {
    await _controller.connect(endpoint);
  }

  Future<void> _connectManual() async {
    final host = _hostController.text.trim();
    if (host.isEmpty) return;
    FocusScope.of(context).unfocus();
    await _controller.connectManual(host, kDefaultPtpPort);
  }

  Future<void> _openLiveView() async {
    final endpoint = _controller.selected;
    final host = endpoint?.host ?? kDirectCameraHost;
    final port = endpoint?.port ?? kDefaultPtpPort;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => LiveViewPage(host: host, port: port),
      ),
    );
  }

  /// Runs the one-tap flow and asks for the password when the only camera
  /// hotspot has no remembered credential.
  Future<void> _probeCamera() async {
    await _controller.probeCamera();
    if (!mounted) return;
    final pending = _controller.pendingPasswordSsid;
    if (pending == null) return;
    _controller.clearPendingPassword();
    await _showJoinDialog(pending);
  }

  /// Routes the unified "连接" button:
  /// a typed SSID wins, then the hotspot picked in the list, and otherwise the
  /// full one-tap flow runs.
  Future<void> _onConnectPressed() async {
    final typedSsid = _ssidController.text.trim();
    if (_showWifiForm && typedSsid.isNotEmpty) {
      await _joinAndConnect(
        typedSsid,
        _passwordController.text.isEmpty ? null : _passwordController.text,
      );
      return;
    }
    final selected = _controller.selectedWifiSsid;
    if (selected != null && selected.isNotEmpty) {
      await _connectToWifi(selected);
      return;
    }
    await _probeCamera();
  }

  /// Joins [ssid] with the remembered password, asking only when none exists.
  Future<void> _connectToWifi(String ssid) async {
    final saved = await _controller.readWifiPassword(ssid);
    if (!mounted) return;
    if (saved == null) {
      await _showJoinDialog(ssid);
      return;
    }
    await _joinAndConnect(ssid, saved.isEmpty ? null : saved);
  }

  /// Joins [ssid] and completes the handshake once the link is ready.
  ///
  /// A confirmed wrong password pops the password dialog right away (the
  /// stale password was already cleared); every other failure keeps the
  /// password and only explains what to do.
  Future<void> _joinAndConnect(String ssid, String? password) async {
    final result = await _controller.joinWifi(ssid, password: password);
    if (!mounted) return;
    if (!result.ok) {
      if (result.authFailed) {
        // 确证密码错：旧密码已被清掉，空框要求重输。
        await _showJoinDialog(ssid, authFailed: true);
      } else if (result.passwordNeedsReview) {
        // 未确证：密码保留，弹框预填旧密码，用户核对后直接确认即可。
        final saved = await _controller.readWifiPassword(ssid);
        await _showJoinDialog(ssid, prefill: saved);
      } else {
        _showHint(_controller.message ?? tr('连接失败'));
      }
      return;
    }
    await _controller.discoverAfterJoin();
  }

  /// Asks for the camera password. Returns without any side effect when the
  /// dialog is dismissed.
  Future<void> _showJoinDialog(
    String ssid, {
    bool authFailed = false,
    String? prefill,
  }) async {
    // The dialog owns its TextEditingController and disposes it in State.dispose,
    // i.e. after the route's exit animation has fully removed the TextField.
    final entered = await showDialog<String>(
      context: context,
      builder: (_) => _JoinWifiDialog(
        ssid: ssid,
        authFailed: authFailed,
        initialPassword: prefill,
      ),
    );
    if (entered == null || !mounted) return;
    await _joinAndConnect(ssid, entered.isEmpty ? null : entered);
  }


  void _showHint(String text) {
    if (!mounted) return;
    final firstLine = text.split('\n').first;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(firstLine)),
    );
  }

  String _signalLabel(int rssi) {
    if (rssi >= -60) return tr('信号强');
    if (rssi >= -75) return tr('信号中');
    return tr('信号弱');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) _controller.dispose();
    _hostController.dispose();
    _ssidController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phase = _controller.phase;
    final report = _controller.report;
    final busy = _controller.isBusy || _controller.wifiScanBusy;
    final statusText = _controller.message ?? tr('尚未探测');
    final statusColor = phase == ConnectionPhase.failed
        ? theme.colorScheme.error
        : theme.colorScheme.primary;
    final networks = _showAllWifi
        ? _controller.visibleWifiNetworks
        : _controller.cameraWifiNetworks;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          child: InkWell(
            key: const ValueKey<String>('status-toggle'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _showDetails = !_showDetails),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: <Widget>[
                  if (busy)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      statusText,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(color: statusColor),
                    ),
                  ),
                  Text(
                    _showDetails ? tr('收起') : tr('展开'),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    _showDetails ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_showDetails) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            '${tr('PTP/IP，相机热点模式')} · ${tr('当前阶段')}：${phase.name}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: _ActionTile(
                  key: const ValueKey<String>('probe-camera-button'),
                  icon: Icons.wifi_find,
                  label: tr('探测相机'),
                  onPressed: busy ? null : _probeCamera,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionTile(
                  key: const ValueKey<String>('specify-wifi-button'),
                  icon: Icons.wifi_tethering,
                  label: tr('指定 Wi-Fi'),
                  onPressed: () =>
                      setState(() => _showWifiForm = !_showWifiForm),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionTile(
                  key: const ValueKey<String>('live-view-button'),
                  icon: Icons.videocam_outlined,
                  label: tr('进入取景'),
                  onPressed: phase == ConnectionPhase.connected
                      ? _openLiveView
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          tr('检测到的相机热点'),
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      if (_controller.wifiScanBusy)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  if (_controller.wifiScanMessage != null) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      _controller.wifiScanMessage!,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  for (final network in networks)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.wifi_tethering_outlined),
                      title: Text(network.ssid),
                      subtitle: Text(
                        '${tr('疑似索尼相机热点')} · ${_signalLabel(network.rssi)}',
                      ),
                      selected: network.ssid == _controller.selectedWifiSsid,
                      trailing: network.ssid == _controller.selectedWifiSsid
                          ? Text(tr('已选'))
                          : null,
                      onTap: () => _controller.selectWifi(network.ssid),
                    ),
                  if (networks.isEmpty && !_controller.wifiScanBusy) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      tr('提示：相机需开启「使用智能手机控制」并停在等待连接界面'),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          tr('显示所有 Wi-Fi'),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      Switch(
                        key: const ValueKey<String>('show-all-wifi-switch'),
                        value: _showAllWifi,
                        onChanged: (bool value) =>
                            setState(() => _showAllWifi = value),
                      ),
                    ],
                  ),
                  InkWell(
                    onTap: () => setState(() => _showManual = !_showManual),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            _showManual
                                ? Icons.expand_less
                                : Icons.expand_more,
                            size: 18,
                          ),
                          const SizedBox(width: 4),
                          Text(tr('手动连接'), style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ),
                  if (_showManual) ...<Widget>[
                    const SizedBox(height: 8),
                    TextField(
                      controller: _hostController,
                      decoration: InputDecoration(
                        labelText: tr('相机 IP'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: busy ? null : _connectManual,
                      child: Text(tr('手动连接')),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (_showWifiForm) ...<Widget>[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      tr('连接相机 Wi-Fi'),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _ssidController,
                      decoration: InputDecoration(
                        labelText: tr('热点名称（SSID）'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    // 相机密码区分大小写：关掉输入法的自动更正与联想，
                    // 否则 `t` 可能被改成 `T`（真机存成过 fUp6T9me）。
                    TextField(
                      controller: _passwordController,
                      obscureText: !_showWifiPassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: tr('密码（可选）'),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _showWifiPassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          tooltip: _showWifiPassword
                              ? tr('隐藏密码')
                              : tr('显示密码'),
                          onPressed: () => setState(
                            () => _showWifiPassword = !_showWifiPassword,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey<String>('connect-button'),
            onPressed: busy ? null : _onConnectPressed,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Text(tr('连接')),
          ),
          const SizedBox(height: 12),
          Text(tr('发现的相机'), style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          if (_controller.endpoints.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  busy
                      ? tr('正在发现相机…')
                      : tr('暂无发现结果，可点「探测相机」或使用下方手动 IP'),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            )
          else
            for (final endpoint in _controller.endpoints)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: Text(endpoint.address),
                  subtitle: Text(_sourceLabel(endpoint.source)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: busy ? null : () => _connectTo(endpoint),
                ),
              ),
          if (report?.guidance != null &&
              (report?.pairingSteps?.isNotEmpty ?? false)) ...<Widget>[
            const SizedBox(height: 12),
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      report!.guidance!.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < report.pairingSteps!.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '${i + 1}. ${report.pairingSteps![i]}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (report?.initiatorGuidMasked != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              '${tr('本机 GUID')}：${report!.initiatorGuidMasked}'
                  '${report.guidCreated ? '（${tr('首次生成并保存')}）' : '（${tr('已保存')}）'}',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Text(tr('探测日志'), style: theme.textTheme.titleSmall),
              const SizedBox(width: 8),
              IconButton(
                onPressed: () => setState(() => _showLogs = !_showLogs),
                icon: Icon(_showLogs ? Icons.expand_less : Icons.expand_more),
                tooltip: tr('展开/收起'),
              ),
            ],
          ),
          if (_showLogs) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectionArea(
                child: Text(
                  _logText(report, busy),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    height: 1.45,
                  ),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }

  /// Probe log area: the native Wi-Fi join diagnostics plus the protocol logs.
  String _logText(ProbeReport? report, bool busy) {
    final detail = _controller.wifiJoinDetail;
    final lines = <String>[
      if (detail != null && detail.isNotEmpty)
        '${tr('最近一次连接诊断')}：$detail',
      ...?report?.logs,
    ];
    if (lines.isEmpty) return busy ? tr('等待相机响应…') : tr('暂无日志');
    return lines.join('\n');
  }


  String _sourceLabel(DiscoverySource source) {
    switch (source) {
      case DiscoverySource.direct:
        return tr('直连热点');
      case DiscoverySource.ssdp:
        return tr('SSDP 发现');
      case DiscoverySource.manual:
        return tr('手动输入');
    }
  }
}

/// Rounded-rectangle action tile used by the top row of the operation area.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onPressed != null;
    final foreground = enabled
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.onSurfaceVariant;
    return Material(
      color: enabled
          ? theme.colorScheme.primary
          : theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 14, color: foreground),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(color: foreground),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JoinWifiDialog extends StatefulWidget {
  const _JoinWifiDialog({
    required this.ssid,
    this.authFailed = false,
    this.initialPassword,
  });

  final String ssid;

  /// Whether the previous attempt failed with a confirmed wrong password.
  final bool authFailed;

  /// Pre-filled credential (used when the password was kept but needs review).
  final String? initialPassword;

  @override
  State<_JoinWifiDialog> createState() => _JoinWifiDialogState();
}

class _JoinWifiDialogState extends State<_JoinWifiDialog> {
  late final TextEditingController _passwordController =
      TextEditingController(text: widget.initialPassword ?? '');

  /// Whether the password field hides the characters.
  bool _obscurePassword = true;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('连接相机 Wi-Fi')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(widget.ssid, style: Theme.of(context).textTheme.titleSmall),
          if (widget.authFailed) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              tr('密码不正确：请重新输入相机屏幕上的密码'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 8),
          // 相机密码区分大小写：关掉输入法的自动更正与联想，并允许显示
          // 明文，让用户能逐字核对（真机出现过 fUp6t9me 被存成 fUp6T9me）。
          TextField(
            controller: _passwordController,
            obscureText: !_obscurePassword,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: tr('密码（可选）'),
              helperText: tr('相机屏幕显示的密码；无密码留空'),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
                tooltip: _obscurePassword ? tr('隐藏密码') : tr('显示密码'),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop<String>(),
          child: Text(tr('取消')),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context).pop<String>(_passwordController.text),
          child: Text(tr('连接 Wi-Fi')),
        ),
      ],
    );
  }
}
