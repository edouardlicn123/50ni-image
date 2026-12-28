import 'package:flutter/material.dart';
import 'package:phonekit/phonekit.dart';

/// Connect entry point. M0 skeleton only; discovery/pairing land in M2.
class ConnectPage extends StatelessWidget {
  const ConnectPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ThemedAppBar(title: tr('连接相机')),
      body: EmptyState(
        icon: Icons.wifi_tethering,
        title: tr('尚未连接'),
        hint: tr('M0 工程骨架：连接、取景与浏览功能将在后续里程碑接入。'),
      ),
    );
  }
}
