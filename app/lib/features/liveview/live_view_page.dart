import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phonekit/phonekit.dart';
import 'package:protocol/protocol.dart';

import '../../data/capture_controller.dart';
import '../../data/live_view_controller.dart';
import 'property_panel.dart';

/// Builds the M4 capture controller for a connected session (tests inject a
/// faster-configured one).
typedef CaptureControllerFactory = CaptureController Function(
  CaptureSession session,
);

/// M3/M4 LiveView screen: latest JPEG frame, status bar, shutter / record
/// buttons, parameter panel and PostView preview.
class LiveViewPage extends StatefulWidget {
  const LiveViewPage({
    super.key,
    required this.host,
    this.port = 15740,
    this.controller,
    this.captureControllerFactory,
  });

  final String host;
  final int port;

  /// Injectable controller (tests). Defaults to a real socket-backed one.
  final LiveViewController? controller;

  /// Injectable capture controller factory (tests).
  final CaptureControllerFactory? captureControllerFactory;

  @override
  State<LiveViewPage> createState() => _LiveViewPageState();
}

class _LiveViewPageState extends State<LiveViewPage>
    with WidgetsBindingObserver {
  late final LiveViewController _controller;
  late final bool _ownsController;
  CaptureController? _capture;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? LiveViewController();
    _controller.addListener(_onChanged);
    if (_ownsController &&
        !_controller.isConnected &&
        !_controller.isStarting) {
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
    _syncCapture();
    if (mounted) setState(() {});
  }

  void _onCaptureChanged() {
    if (mounted) setState(() {});
  }

  /// Binds a [CaptureController] to the current session (recreated after a
  /// reconnect) and disposes it when the session goes away.
  void _syncCapture() {
    final session = _controller.session;
    if (session == null) {
      _disposeCapture();
      return;
    }
    if (_capture?.session == session) return;
    _disposeCapture();
    final factory = widget.captureControllerFactory ??
        (CaptureSession s) => CaptureController(
              s,
              runExclusive: _controller.runWithPollingPaused,
              onCaptureLog: _controller.addLog,
            );
    final capture = factory(session);
    capture.addListener(_onCaptureChanged);
    _capture = capture;
  }

  void _disposeCapture() {
    final capture = _capture;
    _capture = null;
    if (capture != null) {
      capture.removeListener(_onCaptureChanged);
      capture.dispose();
    }
  }

  Future<void> _onShutterPressed() async {
    final capture = _capture;
    if (capture == null) return;
    await capture.captureStill();
    if (!mounted) return;
    final postView = capture.postView;
    if (postView == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _PostViewDialog(postView: postView),
    );
    capture.dismissPostView();
  }

  Future<void> _onRecordPressed() async {
    final capture = _capture;
    if (capture == null) return;
    await capture.toggleRecording();
    unawaited(_controller.refreshStatus());
  }

  void _openParameters() {
    final capture = _capture;
    if (capture == null) return;
    unawaited(showPropertyPanel(context, capture: capture, live: _controller));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onChanged);
    _disposeCapture();
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _syncCapture();
    final theme = Theme.of(context);
    final status = _controller.status;
    final error = _controller.error;
    final capture = _capture;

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
                                if (!_controller.isStarting &&
                                    logs.isNotEmpty) ...[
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
              if (capture != null)
                _CaptureBar(
                  capture: capture,
                  onShutter: _onShutterPressed,
                  onRecord: _onRecordPressed,
                  onParameters: _openParameters,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _CaptureBar extends StatelessWidget {
  const _CaptureBar({
    required this.capture,
    required this.onShutter,
    required this.onRecord,
    required this.onParameters,
  });

  final CaptureController capture;
  final Future<void> Function() onShutter;
  final Future<void> Function() onRecord;
  final VoidCallback onParameters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: capture,
      builder: (context, _) {
        final capturing = capture.isCapturing;
        final recordingBusy = capture.isRecordingBusy;
        final recording = capture.isRecording;
        final seconds = capture.recordingSeconds;
        final busy = capture.isBusy;

        final String? message;
        final bool failed;
        if (capture.captureMessage != null) {
          message = capture.captureMessage;
          failed = capture.captureFailed;
        } else if (capture.recordingMessage != null) {
          message = capture.recordingMessage;
          failed = capture.recordingFailed;
        } else {
          message = null;
          failed = false;
        }

        return Container(
          width: double.infinity,
          color: theme.colorScheme.surfaceContainerHigh,
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (message != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Icon(
                            failed ? Icons.error_outline : Icons.info_outline,
                            size: 16,
                            color: failed
                                ? theme.colorScheme.error
                                : theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              message,
                              key: const ValueKey<String>('capture-message'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: failed ? theme.colorScheme.error : null,
                              ),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      // On Honor ROMs stdout diagnostics are swallowed; show
                      // the last [cap] line on failures so the user can report
                      // the exact camera-side state from the screen.
                      if (failed && capture.captureLogs.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(left: 22, top: 2),
                          child: Text(
                            capture.captureLogs.last,
                            key: const ValueKey<String>('capture-diagnostic'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  IconButton.outlined(
                    key: const ValueKey<String>('open-params'),
                    onPressed: busy ? null : onParameters,
                    icon: const Icon(Icons.tune),
                    tooltip: tr('相机参数'),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SizedBox(
                        width: 56,
                        height: 56,
                        child: IconButton(
                          key: const ValueKey<String>('record-button'),
                          onPressed: busy ? null : onRecord,
                          tooltip: tr(recording ? '停止录像' : '开始录像'),
                          icon: recordingBusy
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Icon(
                                  recording
                                      ? Icons.stop_circle
                                      : Icons.fiber_manual_record,
                                  size: 34,
                                  color: recording
                                      ? Colors.red
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                        ),
                      ),
                      if (recording)
                        Text(
                          seconds == null
                              ? tr('录像中')
                              : '${tr('录像中')} · ${seconds}s',
                          key: const ValueKey<String>('recording-indicator'),
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: Colors.red),
                        ),
                    ],
                  ),
                  SizedBox(
                    width: 68,
                    height: 68,
                    child: IconButton.filled(
                      key: const ValueKey<String>('shutter-button'),
                      onPressed: busy ? null : onShutter,
                      iconSize: 34,
                      tooltip: tr('拍摄'),
                      icon: capturing
                          ? const SizedBox(
                              width: 26,
                              height: 26,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.camera_alt),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PostViewDialog extends StatelessWidget {
  const _PostViewDialog({required this.postView});

  final PostViewResult postView;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bytes = postView.jpeg.length;
    final sizeLabel = bytes >= 1024 * 1024
        ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${(bytes / 1024).round()} KB';
    return AlertDialog(
      key: const ValueKey<String>('post-view-dialog'),
      title: Text(tr('拍摄预览')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 420),
            child: Image.memory(postView.jpeg, fit: BoxFit.contain),
          ),
          const SizedBox(height: 8),
          Text(
            '${postView.filename} · $sizeLabel',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('关闭')),
        ),
      ],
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
