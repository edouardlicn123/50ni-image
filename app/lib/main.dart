import 'package:flutter/material.dart';
import 'package:phonekit/phonekit.dart';

import 'app.dart';
import 'l10n/tables.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // M0 skeleton: default to Chinese. Persisted language settings arrive with
  // the settings feature (M7).
  L10n.init('zh', tables: kTranslationTables);
  runApp(const FiftyNiApp());
}
