import 'package:flutter/material.dart';

import 'camera/camera_gate.dart';
import 'l10n/app_localizations.dart';
import 'money/money_watcher.dart';
import 'screens/camera_screen.dart';

/// التطبيق بالعربي المصري ومن اليمين للشمال.
class AinApp extends StatelessWidget {
  const AinApp({super.key, required this.gate, required this.money});

  final CameraGate gate;
  final MoneyWatcher money;

  static const locale = Locale('ar');

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppStrings.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: AppStrings.localizationsDelegates,
      theme: ThemeData(brightness: Brightness.dark, colorSchemeSeed: Colors.yellow),
      home: CameraScreen(gate: gate, money: money),
    );
  }
}
