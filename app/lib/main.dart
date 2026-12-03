import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'camera/camera_adapter.dart';
import 'camera/camera_gate.dart';
import 'camera/permission_adapter.dart';
import 'l10n/app_localizations.dart';
import 'money/money_detector.dart';
import 'money/money_logic.dart';
import 'money/money_settings.dart';
import 'money/money_watcher.dart';
import 'navigation/app_nav.dart';
import 'reminders/alarm_adapter.dart';
import 'reminders/reminder_service.dart';
import 'reminders/reminder_settings.dart';
import 'reminders/reminder_store.dart';
import 'settings/app_settings.dart';
import 'speech/speaker.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('assets/model/efficientdet-license.txt');
    yield LicenseEntryWithLineBreaks(['EfficientDet-Lite0 (Google)'], license);
  });
  // بالطول بس: لقطات الكاميرا بتتلف للموديل على الاتجاه ده (frame_converter.dart).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final settings = await MoneySettings.load();
  final reminderSettings = await ReminderSettings.load();
  final strings = lookupAppStrings(AinApp.locale);
  // صوت واحد للفلوس والتذكيرات (عشان مايتكلموش فوق بعض).
  final speaker = PhoneSpeaker();
  final gate = CameraGate(
    permission: const PermissionHandlerAdapter(),
    camera: PluginCameraAdapter(),
  );
  final money = MoneyWatcher(
    detector: TfliteMoneyDetector(settings),
    logic: MoneyLogic(settings),
    speaker: speaker,
    strings: strings,
  );
  final reminders = ReminderService(
    repository: ReminderRepository(SharedPrefsStore(), maxLog: reminderSettings.maxLogEntries),
    alarms: LocalNotificationsAlarms(strings),
    settings: reminderSettings,
    strings: strings,
    speaker: speaker,
  );
  final appSettings = AppSettings(
    store: SharedPrefsStore(),
    speaker: speaker,
    config: await SpeechConfig.load(),
    strings: strings,
  );
  // الصوت الأول (مرة واحدة)، وبعدين السرعة والصوت اللي المستخدم اختارهم.
  await speaker.init();
  await appSettings.load();
  // أول مرة: أول تشغيل (UC-01). بعد كده: الرئيسية.
  final nav = AppNav(start: firstPage(onboarded: appSettings.onboarded));
  runApp(AinApp(nav: nav, gate: gate, money: money, reminders: reminders, settings: appSettings));
  // بعد ما الشاشة تظهر: التذكيرات تتجدول تاني، ولو التطبيق اتفتح من تذكير صفحته تظهر.
  await reminders.start(onAlert: nav.showReminder);
}
