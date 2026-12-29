import 'package:flutter/material.dart';
import 'package:phonekit/phonekit.dart';
import 'package:protocol/protocol.dart';

/// Default camera endpoint while the camera acts as its own access point.
/// M2 replaces this hard-coded address with discovery.
const String kDefaultCameraHost = '192.168.122.1';
const int kDefaultCameraPort = 15740;

/// M1 probe screen: runs [HandshakeProbe] against the camera and shows the
/// packet-level log. Used to settle open protocol questions on real hardware
/// before the full session layer exists.
class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key, this.probeOnStart = true});

  final bool probeOnStart;

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  bool _running = false;
  ProbeReport? _report;

  @override
  void initState() {
    super.initState();
    if (widget.probeOnStart) {
      Future<void>.microtask(_runProbe);
    }
  }

  Future<void> _runProbe() async {
    if (_running) return;
    setState(() {
      _running = true;
      _report = null;
    });
    final probe = HandshakeProbe(
      openCommand: () =>
          SocketTransport(kDefaultCameraHost, kDefaultCameraPort),
      openEvent: () => SocketTransport(kDefaultCameraHost, kDefaultCameraPort),
      friendlyName: '50ni-image',
      timeout: const Duration(seconds: 5),
    );
    ProbeReport report;
    try {
      report = await probe.run();
    } catch (e) {
      report = ProbeReport(ok: false, logs: <String>['探测异常：$e']);
    }
    for (final line in report.logs) {
      debugPrint('[probe] $line');
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _report = report;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final report = _report;
    final statusText = _running
        ? tr('正在探测相机…')
        : report == null
            ? tr('尚未探测')
            : report.ok
                ? tr('握手成功')
                : '${tr('握手失败')}（${report.stage ?? '?'}）';
    final statusColor = _running || report == null
        ? theme.colorScheme.primary
        : report.ok
            ? theme.colorScheme.primary
            : theme.colorScheme.error;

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
                      if (_running)
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Icon(
                          report?.ok == true
                              ? Icons.check_circle_outline
                              : Icons.error_outline,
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
                    '$kDefaultCameraHost:$kDefaultCameraPort（${tr('PTP/IP，相机热点模式')}）',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _running ? null : _runProbe,
                    icon: const Icon(Icons.refresh),
                    label: Text(tr('重新探测')),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(tr('探测日志'), style: theme.textTheme.titleSmall),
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
                    ? (_running ? tr('等待相机响应…') : tr('暂无日志'))
                    : report!.logs.join('\n'),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  height: 1.45,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
