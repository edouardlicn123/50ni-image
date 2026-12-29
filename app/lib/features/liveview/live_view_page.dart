import 'package:flutter/material.dart';
import 'package:phonekit/phonekit.dart';
import 'package:protocol/protocol.dart';

import '../../data/live_view_controller.dart';

/// M3 LiveView screen: latest JPEG frame + capability-driven status bar.
class LiveViewPage extends StatefulWidget {
  const LiveViewPage({
    super.key,
    required this.host,
    this.port = 15740,
    this.controller,
  });

  final String host;
  final int port;

  /// Injectable controller (tests). Defaults to a real socket-backed one.
  final LiveViewController? controller;

  @override
  State<LiveViewPage> createState() => _LiveViewPageState();
}

class _LiveViewPageState extends State<LiveViewPage>
    with WidgetsBindingObserver {
  late final LiveViewController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? LiveViewController();
    _controller.addListener(_onChanged);
    if (_ownsController && !_controller.isConnected && !_controller.isStarting) {
      Future<void>.microtask(
        () => _controller.open(host: widget.host, port: widget.port),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _controller.pause();
    } else if (state == AppLifecycleState.resumed) {
      _controller.resume();
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onChanged);
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = _controller.status;
    final error = _controller.error;

    return Scaffold(
      appBar: ThemedAppBar(
        title: tr('实时取景'),
        actions: <Widget>[
          IconButton(
            onPressed: () =>
                _controller.reconnect(host: widget.host, port: widget.port),
            icon: const Icon(Icons.refresh),
            tooltip: tr('重新连接'),
          ),
        ],
      ),
      body: StreamBuilder<LiveViewFrame>(
        stream: _controller.frames,
        builder: (context, snapshot) {
          final frame = snapshot.data;
          final logs = _controller.logs;
          return Column(
            children: <Widget>[
              Expanded(
                child: Container(
                  width: double.infinity,
                  color: Colors.black,
                  alignment: Alignment.center,
                  child: frame != null
                      ? RepaintBoundary(
                          child: Image.memory(
                            frame.jpeg,
                            gaplessPlayback: true,
                            fit: BoxFit.contain,
                          ),
                        )
                      : error != null
                          ? Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                '${tr('取景失败')}：$error',
                                style: theme.textTheme.bodyMedium
                                    ?.copyWith(color: Colors.white),
                                textAlign: TextAlign.center,
                              ),
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                const CircularProgressIndicator(),
                                const SizedBox(height: 12),
                                Text(
                                  _controller.isStarting
                                      ? tr('正在连接相机…')
                                      : tr('等待取景帧…'),
                                  style: theme.textTheme.bodyMedium
                                      ?.copyWith(color: Colors.white70),
                                ),
                                if (!_controller.isStarting && logs.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 24),
                                    child: Text(
                                      logs.last,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: Colors.white38),
                                      textAlign: TextAlign.center,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                ),
              ),
              if (error != null && frame != null)
                Container(
                  width: double.infinity,
                  color: theme.colorScheme.errorContainer,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text(
                    error,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onErrorContainer),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              _StatusStrip(status: status),
            ],
          );
        },
      ),
    );
  }
}

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({required this.status});

  final CameraStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      color: theme.colorScheme.surfaceContainerHigh,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Wrap(
        spacing: 16,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          _chip(context, Icons.battery_std, status.batteryLabel),
          _chip(context, Icons.collections, status.remainingShotsLabel),
          _chip(context, Icons.camera_alt_outlined, status.exposureModeLabel),
          _chip(context, Icons.exposure, status.isoLabel),
          _chip(context, Icons.lens_blur_outlined, status.fNumberLabel),
          _chip(context, Icons.timer_outlined, status.shutterLabel),
          _chip(context, Icons.brightness_6_outlined, status.exposureBiasLabel),
          _chip(context, Icons.wb_sunny_outlined, status.whiteBalanceLabel),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, IconData icon, String value) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 16, color: theme.colorScheme.primary),
        const SizedBox(width: 4),
        Text(value, style: theme.textTheme.labelLarge),
      ],
    );
  }
}
