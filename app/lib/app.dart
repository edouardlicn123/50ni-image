import 'package:flutter/material.dart';
import 'package:phonekit/phonekit.dart';

import 'features/connect/connect_page.dart';

/// Root widget: wires phonekit's theme and locale controllers into MaterialApp.
class FiftyNiApp extends StatelessWidget {
  const FiftyNiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: ThemeController.instance.themeId,
      builder: (context, themeId, _) {
        return ValueListenableBuilder<Locale>(
          valueListenable: L10n.locale,
          builder: (context, locale, __) {
            return MaterialApp(
              title: '50ni-image',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.themeData(AppTheme.byId(themeId)),
              locale: locale,
              supportedLocales: L10n.supportedLocales,
              localizationsDelegates: L10n.delegates,
              home: const ConnectPage(),
            );
          },
        );
      },
    );
  }
}
