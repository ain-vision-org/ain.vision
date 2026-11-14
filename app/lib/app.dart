import 'package:flutter/material.dart';

import 'camera/camera_gate.dart';
import 'l10n/app_localizations.dart';
import 'money/money_watcher.dart';
import 'navigation/app_nav.dart';
import 'reminders/reminder_service.dart';
import 'settings/app_settings.dart';
import 'screens/ain_shell.dart';
import 'theme/ain_theme.dart';

/// التطبيق بالعربي المصري ومن اليمين للشمال.
class AinApp extends StatelessWidget {
  const AinApp({
    super.key,
    required this.nav,
    required this.gate,
    required this.money,
    required this.reminders,
    required this.settings,
  });

  final AppNav nav;
  final CameraGate gate;
  final MoneyWatcher money;
  final ReminderService reminders;
  final AppSettings settings;

  static const locale = Locale('ar');

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppStrings.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: AppStrings.localizationsDelegates,
      theme: buildAinTheme(),
      home: AinShell(nav: nav, gate: gate, money: money, reminders: reminders, settings: settings),
    );
  }
}
