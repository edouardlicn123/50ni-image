import 'package:flutter/material.dart';
import 'package:phonekit/phonekit.dart';

import '../../data/connection_controller.dart';
import '../../services/camera_discovery.dart';
import '../liveview/live_view_page.dart';

/// M2 connection screen: prepare network/permissions, discover cameras, connect
/// to a discovered endpoint or a manually entered IP, and show pairing
/// guidance / probe logs. The M1 probe log is retained as a diagnostics view.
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
  bool _showWifiForm = false;
  bool _showLogs = true;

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

  Future<void> _joinWifi() async {
    final ssid = _ssidController.text.trim();
    if (ssid.isEmpty) return;
    FocusScope.of(context).unfocus();
    await _joinAndConnect(
      ssid,
      _passwordController.text.isEmpty ? null : _passwordController.text,
    );
  }

  Future<void> _scanWifi() async {
    FocusScope.of(context).unfocus();
    await _controller.scanWifi();
  }

  /// Joins [ssid], re-discovers the camera on that link and auto-connects when
  /// exactly one endpoint answers.
  Future<void> _joinAndConnect(String ssid, String? password) async {
    final ok = await _controller.joinWifi(ssid, password: password);
    if (!ok) return;
    final found = await _controller.discover();
    if (found.isNotEmpty) {
      await _controller.connect(found.first);
    }
  }

  Future<void> _showJoinDialog(String ssid) async {
    // The dialog owns its TextEditingController and disposes it in State.dispose,
    // i.e. after the route's exit animation has fully removed the TextField.
    final password = await showDialog<String>(
      context: context,
      builder: (_) => _JoinWifiDialog(ssid: ssid),
    );
    if (password == null || !mounted) return;
    await _joinAndConnect(ssid, password.isEmpty ? null : password);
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
    final statusText = _controller.message ?? tr('尚未探测');
    final statusColor = phase == ConnectionPhase.failed
        ? theme.colorScheme.error
        : theme.colorScheme.primary;

    return Scaffold(
      appBar: ThemedAppBar(title: tr('连接相机')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      if (_controller.isBusy)
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Icon(
                          phase == ConnectionPhase.connected
                              ? Icons.check_circle_outline
                              : phase == ConnectionPhase.failed
                                  ? Icons.error_outline
                                  : Icons.wifi_outlined,
                          color: statusColor,
                        ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          statusText,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(color: statusColor),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${tr('PTP/IP，相机热点模式')} · ${tr('当前阶段')}：${phase.name}',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      FilledButton.icon(
                        onPressed:
                            _controller.isBusy ? null : _prepareAndDiscover,
                        icon: const Icon(Icons.refresh),
                        label: Text(tr('重新探测')),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey<String>('scan-wifi-button'),
                        onPressed:
                            _controller.isBusy || _controller.wifiScanBusy
                                ? null
                                : _scanWifi,
                        icon: const Icon(Icons.wifi_find),
                        label: Text(tr('检测相机 Wi-Fi')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            setState(() => _showWifiForm = !_showWifiForm),
                        icon: const Icon(Icons.wifi_tethering),
                        label: Text(tr('指定 Wi-Fi')),
                      ),
                      if (phase == ConnectionPhase.connected)
                        FilledButton.icon(
                          onPressed: _openLiveView,
                          icon: const Icon(Icons.videocam_outlined),
                          label: Text(tr('进入取景')),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_showWifiForm) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(tr('连接相机 Wi-Fi'), style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _ssidController,
                      decoration: InputDecoration(
                        labelText: tr('热点名称（SSID）'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _passwordController,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: tr('密码（可选）'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _controller.isBusy ? null : _joinWifi,
                      child: Text(tr('连接 Wi-Fi')),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (_controller.wifiScanBusy ||
              _controller.wifiScanMessage != null ||
              _controller.cameraWifiNetworks.isNotEmpty) ...[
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
                    if (_controller.wifiScanMessage != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _controller.wifiScanMessage!,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    for (final network in _controller.cameraWifiNetworks)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.wifi_tethering_outlined),
                        title: Text(network.ssid),
                        subtitle: Text(
                          '${tr('疑似索尼相机热点')} · ${_signalLabel(network.rssi)}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showJoinDialog(network.ssid),
                      ),
                    if (_controller.cameraWifiNetworks.isEmpty &&
                        !_controller.wifiScanBusy &&
                        !_controller.isBusy) ...[
                      const SizedBox(height: 4),
                      Text(
                        tr('提示：相机需开启「使用智能手机控制」并停在等待连接界面'),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(tr('发现的相机'), style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          if (_controller.endpoints.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _controller.isBusy
                      ? tr('正在发现相机…')
                      : tr('暂无发现结果，可点「检测相机 Wi-Fi」或使用下方手动 IP'),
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
                  onTap: _controller.isBusy ? null : () => _connectTo(endpoint),
                ),
              ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(tr('手动连接'), style: theme.textTheme.titleSmall),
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
                    onPressed: _controller.isBusy ? null : _connectManual,
                    child: Text(tr('连接')),
                  ),
                ],
              ),
            ),
          ),
          if (report?.guidance != null &&
              (report?.pairingSteps?.isNotEmpty ?? false)) ...[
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
          if (report?.initiatorGuidMasked != null) ...[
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
          if (_showLogs) ...[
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
                  (report?.logs.isEmpty ?? true)
                      ? (_controller.isBusy ? tr('等待相机响应…') : tr('暂无日志'))
                      : report!.logs.join('\n'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    height: 1.45,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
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

class _JoinWifiDialog extends StatefulWidget {
  const _JoinWifiDialog({required this.ssid});

  final String ssid;

  @override
  State<_JoinWifiDialog> createState() => _JoinWifiDialogState();
}

class _JoinWifiDialogState extends State<_JoinWifiDialog> {
  final TextEditingController _passwordController = TextEditingController();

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
          const SizedBox(height: 8),
          TextField(
            controller: _passwordController,
            obscureText: true,
            decoration: InputDecoration(
              labelText: tr('密码（可选）'),
              helperText: tr('相机屏幕显示的密码；无密码留空'),
              border: const OutlineInputBorder(),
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
