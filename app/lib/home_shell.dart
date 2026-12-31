import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phonekit/phonekit.dart';

import 'data/connection_controller.dart';
import 'features/connect/connect_page.dart';
import 'features/connect/connection_status_chip.dart';
import 'features/faq/faq_page.dart';
import 'features/settings/settings_page.dart';

/// Root shell: a compact "50ni" top bar with a shared connection status chip
/// and a Material 3 bottom navigation bar with four destinations.
///
/// 主页 = lightweight overview (reserved for future image browsing),
/// 相机 = the camera connection settings screen (moved from the old 主页),
/// 设置 / 常见问题 = settings and FAQ.
/// The shell owns the only [Scaffold], so a snack bar always lands on the
/// visible shell instead of a hidden tab, and the [ConnectionController] (and
/// therefore the status lamp) survives tab switches.
///
/// This widget is the composition root of the UI: it is the only place that
/// knows all feature screens (features never import each other).
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    this.probeOnStart = true,
    this.controller,
  });

  /// Whether the camera connection tab prepares the network and scans on
  /// first build.
  final bool probeOnStart;

  /// Injectable controller (tests). Defaults to a real M2 controller.
  final ConnectionController? controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final ConnectionController _controller;
  late final bool _ownsController;

  /// Index of the visible destination.
  int _index = 0;

  /// The camera connection tab is always alive (its network work must not
  /// restart when the user comes back); settings and FAQ are built lazily.
  bool _visitedSettings = false;
  bool _visitedFaq = false;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? ConnectionController();
  }

  @override
  void dispose() {
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  /// "忘记相机密码": drops the stored password of the current camera.
  ///
  /// Silent by design — no confirmation, no snack bar (design/05 §5.5).
  Future<void> _forgetCameraPassword() async {
    final ssid = _controller.cameraSsid;
    if (ssid == null || ssid.isEmpty) return;
    await _controller.forgetWifiPassword(ssid);
  }

  void _onDestinationSelected(int index) {
    if (index == 2) _visitedSettings = true;
    if (index == 3) _visitedFaq = true;
    setState(() => _index = index);
  }

  /// One tap on the status lamp: switch Wi-Fi straight back to the last
  /// remembered camera hotspot (design/10 §4.4).
  Future<void> _onStatusTap() async {
    if (_controller.isBusy || _controller.wifiScanBusy) return;
    await _controller.reconnectLastCamera();
    if (!mounted) return;
    final message = _controller.message;
    if (message != null && _controller.phase != ConnectionPhase.connected) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr(message))),
      );
    }
  }

  PreferredSizeWidget _buildTopBar(BuildContext context) {
    final palette = context.palette;
    final hasGradient = palette.navStart != palette.navEnd;
    return AppBar(
      backgroundColor: palette.navStart,
      foregroundColor: Colors.white,
      centerTitle: false,
      titleSpacing: 0,
      systemOverlayStyle: SystemUiOverlayStyle.light
          .copyWith(statusBarColor: Colors.transparent),
      shape: Border(bottom: BorderSide(color: palette.navAccent, width: 2)),
      flexibleSpace: hasGradient
          ? DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: <Color>[palette.navStart, palette.navEnd],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
              ),
            )
          : null,
      title: Row(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text(
              '50ni',
              key: const ValueKey<String>('brand-title'),
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(color: Colors.white),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ConnectionStatusChip(
              connected: _controller.isCameraConnected,
              label: tr(_controller.connectionLabel),
              onTap: _onStatusTap,
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => _buildTopBar(context),
        ),
      ),
      body: IndexedStack(
        index: _index,
        children: <Widget>[
          _HomeOverviewPage(
            onOpenCamera: () => _onDestinationSelected(1),
          ),
          ConnectPage(
            probeOnStart: widget.probeOnStart,
            controller: _controller,
          ),
          _visitedSettings
              ? SettingsPage(onForgetPassword: _forgetCameraPassword)
              : const SizedBox.shrink(),
          _visitedFaq ? const FaqPage() : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: theme.colorScheme.surface,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          indicatorColor: theme.colorScheme.primary.withValues(alpha: 0.14),
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _onDestinationSelected,
          destinations: <NavigationDestination>[
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: tr('主页'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.camera_alt_outlined),
              selectedIcon: const Icon(Icons.camera_alt),
              label: tr('相机'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings),
              label: tr('设置'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.help_outline),
              selectedIcon: const Icon(Icons.help),
              label: tr('常见问题'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lightweight landing page for 主页 (D42).
///
/// The home slot is reserved for future image browsing; V1 only shows the
/// current camera status and a shortcut to the camera connection screen.
class _HomeOverviewPage extends StatelessWidget {
  const _HomeOverviewPage({required this.onOpenCamera});

  final VoidCallback onOpenCamera;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(tr('相机连接状态'), style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(tr('首页日后用于图片浏览；连接相机请前往「相机」页。'),
                  style: theme.textTheme.bodyMedium),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey<String>('open-camera-settings'),
                onPressed: onOpenCamera,
                icon: const Icon(Icons.camera_alt_outlined),
                label: Text(tr('相机连接设置')),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
