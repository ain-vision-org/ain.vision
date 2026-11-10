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
import 'speech/speaker.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // بالطول بس: لقطات الكاميرا بتتلف للموديل على الاتجاه ده (frame_converter.dart).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final settings = await MoneySettings.load();
  final gate = CameraGate(
    permission: const PermissionHandlerAdapter(),
    camera: PluginCameraAdapter(),
  );
  final money = MoneyWatcher(
    detector: TfliteMoneyDetector(settings),
    logic: MoneyLogic(settings),
    speaker: PhoneSpeaker(),
    strings: lookupAppStrings(AinApp.locale),
  );
  // الرئيسية هي أول شاشة. أول تشغيل بيفتح لوحده أول مرة في T15.
  runApp(AinApp(nav: AppNav(), gate: gate, money: money));
}
