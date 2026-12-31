import 'package:flutter/material.dart';

import 'domain/settings/app_settings.dart';
import 'l10n/l10n.dart';
import 'presentation/screens/dashboard_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.instance.load();
  runApp(const JwFusionApp());
}

class JwFusionApp extends StatelessWidget {
  const JwFusionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        return MaterialApp(
          title: 'JW Fusion',
          debugShowCheckedModeBanner: false,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: switch (AppSettings.instance.language) {
            final code? => Locale(code),
            null => null, // the device's language, or English
          },
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          themeMode: AppSettings.instance.themeMode,
          home: const DashboardScreen(),
        );
      },
    );
  }

  static ThemeData _theme(Brightness brightness) => ThemeData(
        colorSchemeSeed: const Color(0xFF4A6DA7),
        brightness: brightness,
        visualDensity: VisualDensity.comfortable,
      );
}
