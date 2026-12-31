import 'package:flutter/material.dart';
import 'package:phonekit/phonekit.dart';

/// Compact connection status displayed next to the "50ni" logo in the shell
/// top bar: a red/green lamp plus the current camera label.
///
/// Tapping it switches Wi-Fi straight back to the last remembered camera
/// hotspot. The [onSettingsTap] hook is reserved for a future "manage camera
/// names / pick camera" entry; V1 does not render any settings control.
class ConnectionStatusChip extends StatelessWidget {
  const ConnectionStatusChip({
    super.key,
    required this.connected,
    required this.label,
    required this.onTap,
    this.onSettingsTap,
  });

  /// Green when the app has completed the PTP handshake with the camera.
  final bool connected;

  /// User-facing name: manual alias (future) > camera Wi-Fi SSID > 未连接.
  final String label;

  /// Switch Wi-Fi back to the last remembered camera hotspot.
  final VoidCallback onTap;

  /// Reserved extension point for future camera nickname / selection settings.
  final VoidCallback? onSettingsTap;

  @override
  Widget build(BuildContext context) {
    final lampColor = connected ? Colors.greenAccent : Colors.redAccent;
    return Semantics(
      button: true,
      label: tr('连接上次相机 Wi-Fi'),
      child: InkWell(
        key: const ValueKey<String>('connection-indicator'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: lampColor,
                  shape: BoxShape.circle,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: lampColor.withValues(alpha: 0.55),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  key: const ValueKey<String>('connection-label'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.white,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
