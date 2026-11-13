// T13: إضافة تذكير بالضغط من «للعيلة»، وزراير صفحة التذكير.
import 'package:ain/navigation/app_nav.dart';
import 'package:ain/reminders/alarm_adapter.dart';
import 'package:ain/reminders/reminder.dart';
import 'package:ain/reminders/reminder_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';
import 'fakes.dart';

void main() {
  DateTime clock() => DateTime(2026, 11, 10, 8, 0);

  /// الرسالة بتظهر تحت «احفظ»، والقايمة مابتبنيش اللي برّه الشاشة: ننزل لحد ما تبان.
  Future<void> scrollTo(WidgetTester tester, Finder finder) =>
      tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);

  Future<Harness> openAdd(WidgetTester tester, {FakeAlarms? alarms}) async {
    final h = await pumpAin(tester, start: AinPage.settings, alarms: alarms, clock: clock);
    await tapKey(tester, 'family-add-reminder');
    return h;
  }

  testWidgets('«إضافة تذكير» في «للعيلة» بيفتح الشاشة، وكل زرار ليه وصف، والرجوع للإعدادات', (tester) async {
    final handle = tester.ensureSemantics();
    final h = await openAdd(tester);
    expect(h.nav.page, AinPage.addReminder);
    expect(find.text(s.addReminderTitle), findsOneWidget);
    expect(find.byKey(const Key('tab-home')), findsNothing);
    expect(semanticsLabelOf(tester, 'add-save'), s.saveButton);
    expect(semanticsLabelOf(tester, 'add-time'), s.reminderTimeLabel);
    expect(semanticsLabelOf(tester, 'add-repeat'), s.reminderRepeatLabel);
    expect(find.text(s.reminderNameLabel), findsOneWidget);
    expectAllLabelled(tester);

    await pressBack(tester);
    expect(h.nav.page, AinPage.settings);
    handle.dispose();
  });

  testWidgets('اسم جاهز + احفظ: بيتحفظ ويتجدول، وبيقول «اتحفظ»', (tester) async {
    final h = await openAdd(tester);
    await tapKey(tester, 'add-preset-pressure');
    await tester.ensureVisible(find.byKey(const Key('add-save')));
    await tapKey(tester, 'add-save');

    final saved = h.reminders.reminders.single;
    expect(saved.name, s.reminderPresetPressure);
    expect(saved.hour, realReminderSettings().defaultHour);
    expect(saved.repeat, ReminderRepeat.daily);
    expect(h.alarms.scheduled, contains(saved.id));
    await scrollTo(tester, find.text(s.reminderSaved));
    expect(find.text(s.reminderSaved), findsOneWidget);
    expect(find.byKey(const Key('add-warning')), findsNothing);
  });

  testWidgets('الاسم بيتكتب، والتكرار بيتغيّر لما يدوس على الصف', (tester) async {
    final handle = tester.ensureSemantics();
    final h = await openAdd(tester);
    await tester.enterText(find.byKey(const Key('add-name')), 'المية');
    await tester.ensureVisible(find.byKey(const Key('add-repeat')));
    expect(tester.getSemantics(find.byKey(const Key('add-repeat'))).getSemanticsData().value, s.repeatDaily);
    await tapKey(tester, 'add-repeat');
    expect(tester.getSemantics(find.byKey(const Key('add-repeat'))).getSemanticsData().value, s.repeatOnce);
    await tester.ensureVisible(find.byKey(const Key('add-save')));
    await tapKey(tester, 'add-save');
    expect(h.reminders.reminders.single.name, 'المية');
    expect(h.reminders.reminders.single.repeat, ReminderRepeat.once);
    handle.dispose();
  });

  testWidgets('من غير اسم: مابيتحفظش، وبيقول يكتب اسم', (tester) async {
    final h = await openAdd(tester);
    await tester.ensureVisible(find.byKey(const Key('add-save')));
    await tapKey(tester, 'add-save');
    expect(h.reminders.reminders, isEmpty);
    await scrollTo(tester, find.text(s.reminderNameMissing));
    expect(find.text(s.reminderNameMissing), findsOneWidget);
    expect(h.alarms.requestCalls, 0);
  });

  testWidgets('إذن الإشعارات اترفض: شرح وزرار بيفتح الإعدادات', (tester) async {
    final handle = tester.ensureSemantics();
    final h = await openAdd(
      tester,
      alarms: FakeAlarms(granted: const AlarmPermissions(notifications: false, exactAlarms: true)),
    );
    await tapKey(tester, 'add-preset-sugar');
    await tester.ensureVisible(find.byKey(const Key('add-save')));
    await tapKey(tester, 'add-save');
    await scrollTo(tester, find.text(s.notificationsDenied));
    expect(find.text(s.notificationsDenied), findsOneWidget);
    await scrollTo(tester, find.byKey(const Key('add-open-settings')));
    await tapKey(tester, 'add-open-settings');
    expect(h.alarms.settingsCalls, 1);
    expectAllLabelled(tester);
    handle.dispose();
  });

  testWidgets('إذن المنبّهات اترفض: شرح إن التذكير ممكن يتأخر', (tester) async {
    await openAdd(tester, alarms: FakeAlarms(granted: const AlarmPermissions(notifications: true, exactAlarms: false)));
    await tapKey(tester, 'add-preset-doctor');
    await tester.ensureVisible(find.byKey(const Key('add-save')));
    await tapKey(tester, 'add-save');
    await scrollTo(tester, find.text(s.exactAlarmsDenied));
    expect(find.text(s.exactAlarmsDenied), findsOneWidget);
  });

  group('صفحة التذكير', () {
    Future<Harness> ringing(WidgetTester tester) async {
      final h = await pumpAin(tester, clock: clock);
      await h.reminders.add(name: 'دوا الضغط', hour: 9, minute: 0, repeat: ReminderRepeat.daily);
      await h.reminders.handleTap(AlarmTap(payload: h.alarms.scheduled[1]!.payload));
      await tester.pumpAndSettle();
      return h;
    }

    testWidgets('بتظهر بالاسم، وبتقول «ميعاد ...»', (tester) async {
      final h = await ringing(tester);
      expect(h.nav.page, AinPage.reminderAlert);
      expect(find.text('دوا الضغط'), findsOneWidget);
      expect(h.speaker.said.last, s.reminderNow('دوا الضغط'));
    });

    testWidgets('«خدته» بيتسجل ويقفل الصفحة', (tester) async {
      final h = await ringing(tester);
      await tapKey(tester, 'alert-taken');
      await tester.pumpAndSettle();
      expect(h.nav.page, AinPage.home);
      expect(h.reminders.log.single.reminderId, 1);
      // التطبيق مايفضلش يظهر فوق قفل الشاشة.
      expect(h.alarms.releaseCalls, 1);
    });

    testWidgets('«فكّرني بعد ربع ساعة» بيجدول رنّة تانية ويقفل الصفحة', (tester) async {
      final h = await ringing(tester);
      await tapKey(tester, 'alert-snooze');
      await tester.pumpAndSettle();
      expect(h.nav.page, AinPage.home);
      expect(h.alarms.scheduled, contains(1 + ReminderService.snoozeOffset));
      expect(h.reminders.log, isEmpty);
    });
  });

  testWidgets('فيه تذكيرات والإشعارات اتقفلت بعدين: «للعيلة» بيقول إنها مش هترن', (tester) async {
    final handle = tester.ensureSemantics();
    final store = MemoryStore();
    final first = await pumpAin(tester, store: store, clock: clock);
    await first.reminders.add(name: 'a', hour: 9, minute: 0, repeat: ReminderRepeat.daily);
    await tester.pumpWidget(const SizedBox());

    final h = await pumpAin(
      tester,
      start: AinPage.settings,
      store: store,
      clock: clock,
      alarms: FakeAlarms(granted: const AlarmPermissions(notifications: false, exactAlarms: true)),
    );
    await scrollTo(tester, find.byKey(const Key('settings-reminder-warning')));
    expect(find.text(s.notificationsDenied), findsOneWidget);
    await scrollTo(tester, find.byKey(const Key('settings-open-app-settings')));
    await tapKey(tester, 'settings-open-app-settings');
    expect(h.alarms.settingsCalls, 1);
    expectAllLabelled(tester);
    handle.dispose();
  });

  testWidgets('مفيش تذكيرات: مفيش تحذير حتى لو الإذن مقفول', (tester) async {
    await pumpAin(
      tester,
      start: AinPage.settings,
      alarms: FakeAlarms(granted: const AlarmPermissions(notifications: false, exactAlarms: false)),
    );
    expect(find.byKey(const Key('settings-reminder-warning')), findsNothing);
  });
}
