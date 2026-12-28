import 'package:fifty_ni_image/app.dart';
import 'package:fifty_ni_image/l10n/tables.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phonekit/phonekit.dart';

void main() {
  testWidgets('app shell renders the connect placeholder with phonekit theme',
      (tester) async {
    L10n.init('zh', tables: kTranslationTables);
    await tester.pumpWidget(const FiftyNiApp());

    expect(find.text('连接相机'), findsOneWidget);
    expect(find.text('尚未连接'), findsOneWidget);
    expect(find.byIcon(Icons.wifi_tethering), findsOneWidget);
  });
}
