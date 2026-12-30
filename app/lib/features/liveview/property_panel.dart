import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phonekit/phonekit.dart';
import 'package:protocol/protocol.dart';

import '../../data/capture_controller.dart';
import '../../data/live_view_controller.dart';

/// Opens the M4 parameter panel as a modal bottom sheet.
Future<void> showPropertyPanel(
  BuildContext context, {
  required CaptureController capture,
  required LiveViewController live,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => PropertyPanel(capture: capture, live: live),
  );
}

/// Lists the capability-driven camera parameters from `PropertyControl` and
/// writes the chosen option through `PropertyEditor` (`0x9205` + confirm).
class PropertyPanel extends StatelessWidget {
  const PropertyPanel({
    super.key,
    required this.capture,
    required this.live,
  });

  final CaptureController capture;
  final LiveViewController live;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[capture, live]),
      builder: (context, _) {
        final controls = <PropertyControl>[
          for (final code in kParameterPanelCodes)
            if (capture.describe(code) case final control?) control,
        ];
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.72,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    tr('相机参数'),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (controls.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(tr('相机未上报可调参数')),
                  )
                else
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: <Widget>[
                        for (final control in controls)
                          _ControlTile(
                            capture: capture,
                            live: live,
                            control: control,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ControlTile extends StatelessWidget {
  const _ControlTile({
    required this.capture,
    required this.live,
    required this.control,
  });

  final CaptureController capture;
  final LiveViewController live;
  final PropertyControl control;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final writing = capture.isWriting(control.code);
    final result = capture.writeResult(control.code);
    final subtitle = control.writeBlockReason ??
        (result != null
            ? propertyWriteResultText(result)
            : '可选 ${control.options.length} 项');
    final enabled = control.isWritable && !writing;
    return ListTile(
      key: ValueKey<String>('param-${control.code.toRadixString(16)}'),
      enabled: enabled,
      title: Text(
        '${tr(parameterTitle(control.code))} · ${control.currentLabel}',
      ),
      subtitle: Text(
        subtitle,
        style: theme.textTheme.bodySmall?.copyWith(
          color: result != null && !result.ok
              ? theme.colorScheme.error
              : theme.colorScheme.onSurfaceVariant,
        ),
      ),
      leading: writing
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              control.isWritable ? Icons.tune : Icons.lock_outline,
              size: 20,
            ),
      trailing: control.isWritable ? const Icon(Icons.chevron_right) : null,
      onTap: enabled ? () => _pickOption(context) : null,
    );
  }

  Future<void> _pickOption(BuildContext context) async {
    final current = control.currentValue;
    final picked = await showDialog<Object>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return SimpleDialog(
          title: Text(tr(parameterTitle(control.code))),
          children: <Widget>[
            if (control.options.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(tr('相机未提供可选值')),
              ),
            for (final option in control.options)
              SimpleDialogOption(
                onPressed: () => Navigator.of(dialogContext).pop(option.value),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 24,
                      child: option.value.toString() == current.toString()
                          ? Icon(
                              Icons.check,
                              size: 18,
                              color: theme.colorScheme.primary,
                            )
                          : null,
                    ),
                    Expanded(child: Text(option.label)),
                  ],
                ),
              ),
          ],
        );
      },
    );
    if (picked == null) return;
    final result = await capture.writeProperty(control.code, picked);
    if (result?.ok ?? false) {
      unawaited(live.refreshStatus());
    }
  }
}

/// Human-readable text for one [PropertyWriteResult].
String propertyWriteResultText(PropertyWriteResult result) {
  if (result.ok && result.confirmed) return '已写入并确认';
  if (result.ok) {
    final message = result.message;
    if (message == null) return '相机已接受写入，尚未确认新值';
    final hint = result.hint;
    return hint == null ? '已写入但未确认：$message' : '已写入但未确认：$message（$hint）';
  }
  final message = result.message ?? '未知错误';
  final hint = result.hint;
  return hint == null ? '写入失败：$message' : '写入失败：$message（$hint）';
}
