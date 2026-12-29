import 'package:fifty_ni_image/app.dart';
import 'package:fifty_ni_image/l10n/tables.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phonekit/phonekit.dart';

void main() {
  testWidgets('connect page renders probe controls with phonekit theme',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    // Do not hit the network from a widget test.
    await tester.pumpWidget(const FiftyNiApp(probeOnStart: false));

    expect(find.text('连接相机'), findsOneWidget);
    expect(find.text('尚未探测'), findsOneWidget);
    expect(find.text('重新探测'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });
}
