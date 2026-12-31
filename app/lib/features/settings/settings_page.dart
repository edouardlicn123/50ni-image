import 'package:flutter/material.dart';
import 'package:phonekit/phonekit.dart';

/// Opens a minimal colour-theme sheet.
///
/// phonekit's `pickTheme` uses `_ThemeDots`, which puts 63px of dots into a
/// 58px box and overflows a RenderFlex (reproduced in the widget test). We
/// reuse its `AppTheme.presets` / `ThemeController` facts but draw a plain
/// list here; the UI base library is left untouched.
Future<void> _showThemePicker(BuildContext context, String currentId) async {
  final String? picked = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                tr('主题设置'),
                textAlign: TextAlign.center,
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
            for (final AppThemePreset preset in AppTheme.presets)
              ListTile(
                title: Text(tr(preset.label)),
                subtitle: Text(tr(preset.source)),
                trailing: preset.id == currentId
                    ? const Icon(Icons.check_circle)
                    : null,
                onTap: () => Navigator.pop(ctx, preset.id),
              ),
          ],
        ),
      ),
    ),
  );
  if (picked != null) ThemeController.instance.apply(picked);
}

/// Read-mostly settings screen — the body of the "设置" destination of the
/// app shell.
///
/// The password action is owned by the connection controller and passed in as
/// a callback so this feature never depends on `features/connect` or `data/`.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.onForgetPassword});

  /// Silent action: no confirmation, no snack bar (design/05 §5.5).
  final Future<void> Function() onForgetPassword;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          child: ListTile(
            leading: const Icon(Icons.lock_reset_outlined),
            title: Text(tr('忘记相机密码')),
            onTap: () async {
              await onForgetPassword();
            },
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ValueListenableBuilder<String>(
            valueListenable: ThemeController.instance.themeId,
            builder: (BuildContext context, String themeId, _) {
              final preset = AppTheme.byId(themeId);
              return ListTile(
                leading: const Icon(Icons.palette_outlined),
                title: Text(tr('主题设置')),
                subtitle: Text(tr(preset.label)),
                onTap: () => _showThemePicker(context, themeId),
              );
            },
          ),
        ),
      ],
    );
  }
}
