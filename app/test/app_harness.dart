import 'package:ain/app.dart';
import 'package:ain/camera/camera_adapter.dart';
import 'package:ain/camera/camera_gate.dart';
import 'package:ain/camera/permission_adapter.dart';
import 'package:ain/l10n/app_localizations_ar.dart';
import 'package:ain/money/money_logic.dart';
import 'package:ain/money/money_watcher.dart';
import 'package:ain/navigation/app_nav.dart';
import 'package:ain/reminders/reminder_service.dart';
import 'package:ain/reminders/reminder_store.dart';
import 'package:ain/settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

final s = AppStringsAr();

/// التطبيق كله بنسخ وهمية من الكاميرا والإذن والموديل والصوت.
class Harness {
  Harness({
    required this.nav,
    required this.gate,
    required this.permission,
    required this.camera,
    required this.detector,
    required this.speaker,
    required this.money,
    required this.reminders,
    required this.alarms,
    required this.store,
    required this.settings,
  });

  final AppNav nav;
  final CameraGate gate;
  final FakePermission permission;
  final FakeCamera camera;
  final FakeDetector detector;
  final FakeSpeaker speaker;
  final MoneyWatcher money;
  final ReminderService reminders;
  final FakeAlarms alarms;
  final MemoryStore store;
  final AppSettings settings;
}

/// شاشة بمقاس موبايل بالطول (زي Honor X7b تقريبًا).
void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
}

Future<Harness> pumpAin(
  WidgetTester tester, {
  CameraPermission permission = CameraPermission.granted,
  CameraPermission? onRequest,
  CameraOpenResult open = CameraOpenResult.opened,
  bool modelLoads = true,
  bool voice = true,
  bool diagnostics = false,
  bool gpuWorks = true,
  AinPage start = AinPage.home,
  FakeAlarms? alarms,
  MemoryStore? store,
  DateTime Function()? clock,
}) async {
  usePhoneScreen(tester);
  final fakePermission = FakePermission(permission, onRequest: onRequest);
  final camera = FakeCamera(open);
  final gate = CameraGate(permission: fakePermission, camera: camera);
  addTearDown(gate.dispose);
  final detector = FakeDetector(loads: modelLoads, gpuWorks: gpuWorks);
  final speaker = FakeSpeaker(available: voice);
  final money = MoneyWatcher(
    detector: detector,
    logic: MoneyLogic(realSettings()),
    speaker: speaker,
    strings: s,
    showDiagnostics: diagnostics,
  );
  addTearDown(money.dispose);
  final nav = AppNav(start: start);
  addTearDown(nav.dispose);
  final fakeAlarms = alarms ?? FakeAlarms();
  final memory = store ?? MemoryStore();
  final reminders = ReminderService(
    repository: ReminderRepository(memory),
    alarms: fakeAlarms,
    settings: realReminderSettings(),
    strings: s,
    speaker: speaker,
    clock: clock,
  );
  addTearDown(reminders.dispose);
  final settings = AppSettings(store: memory, speaker: speaker, config: realSpeechConfig(), strings: s);
  addTearDown(settings.dispose);
  await settings.load();
  await tester.pumpWidget(AinApp(nav: nav, gate: gate, money: money, reminders: reminders, settings: settings));
  await reminders.start(onAlert: nav.showReminder);
  await tester.pumpAndSettle();
  return Harness(
    nav: nav,
    gate: gate,
    permission: fakePermission,
    camera: camera,
    detector: detector,
    speaker: speaker,
    money: money,
    reminders: reminders,
    alarms: fakeAlarms,
    store: memory,
    settings: settings,
  );
}

/// يدوس على حاجة ويستنى الشاشة تهدى.
Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

/// بينزل في القايمة لحد ما الحاجة دي تبان كلها (القوايم مابتبنيش اللي برّه الشاشة).
Future<void> showKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

/// زي [tapKey] بس بينزل لحد الزرار الأول لو مش باين (في القوايم الطويلة).
Future<void> tapVisible(WidgetTester tester, String key) async {
  await showKey(tester, key);
  await tapKey(tester, key);
}

/// زرار الرجوع في الموبايل.
Future<void> pressBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// كل زرار ظاهر لقارئ الشاشة ليه كلام (مفيش زرار صامت).
void expectAllLabelled(WidgetTester tester) {
  final root = tester.getSemantics(find.byType(Scaffold));
  final unlabelled = <SemanticsNode>[];
  var buttons = 0;
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    final interactive = data.flagsCollection.isButton || data.hasAction(SemanticsAction.tap);
    if (interactive) {
      buttons++;
      if (data.label.trim().isEmpty) unlabelled.add(node);
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(root);
  expect(unlabelled, isEmpty, reason: 'زراير من غير وصف لقارئ الشاشة');
  expect(buttons, greaterThan(0), reason: 'الشاشة لازم يبقى فيها زرار واحد على الأقل');
}

/// الكلام اللي قارئ الشاشة بيقوله لزرار (عشان نتأكد إنه كلمة قصيرة).
String semanticsLabelOf(WidgetTester tester, String key) =>
    tester.getSemantics(find.byKey(Key(key))).getSemanticsData().label;
