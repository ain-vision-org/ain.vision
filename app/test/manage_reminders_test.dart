// T14: «تذكيراتي» (قايمة النهارده والقراية)، والتعديل والمسح بعد تأكيد من «للعيلة».
import 'package:ain/navigation/app_nav.dart';
import 'package:ain/reminders/reminder.dart';
import 'package:ain/reminders/reminder_phrases.dart';
import 'package:ain/reminders/reminder_service.dart';
import 'package:ain/reminders/reminder_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';
import 'fakes.dart';

void main() {
  var now = DateTime(2026, 11, 10, 19, 0);
  DateTime clock() => now;

  setUp(() => now = DateTime(2026, 11, 10, 19, 0));

  group('الجمل', () {
    test('الساعة بالكلام', () {
      expect(clockText(s, 21, 0), s.clockTime('9', s.periodNight));
      expect(clockText(s, 9, 5), s.clockTime('9:05', s.periodMorning));
      expect(clockText(s, 12, 30), s.clockTime('12:30', s.periodNoon));
      expect(clockText(s, 0, 0), s.clockTime('12', s.periodNight));
      expect(clockText(s, 17, 0), s.clockTime('5', s.periodAfternoon));
    });

    test('المدة', () {
      expect(durationText(s, const Duration(hours: 2)), s.durationHours('2'));
      expect(durationText(s, const Duration(minutes: 20)), s.durationMinutes('20'));
      expect(durationText(s, const Duration(hours: 1, minutes: 5)), s.durationHoursMinutes('1', '5'));
      expect(durationText(s, const Duration(seconds: 10)), s.durationMinutes('1'));
    });

    test('تذكيرات النهارده بالترتيب: اليومي، و«مرة واحدة» بتاعة النهارده بس، من غير المقفول', () {
      final items = todayReminders([
        const Reminder(id: 1, name: 'b', hour: 21, minute: 0),
        const Reminder(id: 2, name: 'a', hour: 9, minute: 0),
        const Reminder(id: 3, name: 'off', hour: 10, minute: 0, enabled: false),
        Reminder(id: 4, name: 'today', hour: 15, minute: 0, repeat: ReminderRepeat.once, onceAt: DateTime(2026, 11, 10, 15)),
        Reminder(id: 5, name: 'tomorrow', hour: 8, minute: 0, repeat: ReminderRepeat.once, onceAt: DateTime(2026, 11, 11, 8)),
      ], now);
      expect(items.map((i) => i.reminder.name), ['a', 'today', 'b']);
    });

    test('«ميعاد X الساعة Y. الساعة دلوقتي Z، فاضل W»، ولو عدّى «كان الساعة Y، وعدّى من W»', () {
      const r = Reminder(id: 1, name: 'دوا الضغط', hour: 21, minute: 0);
      final item = (reminder: r, at: DateTime(2026, 11, 10, 21));
      expect(
        reminderSentence(s, item, now),
        s.reminderUpcoming('دوا الضغط', clockText(s, 21, 0), clockText(s, 19, 0), s.durationHours('2')),
      );
      expect(
        reminderSentence(s, item, DateTime(2026, 11, 10, 21, 30)),
        s.reminderPassed('دوا الضغط', clockText(s, 21, 0), s.durationMinutes('30')),
      );
    });
  });

  group('تذكيراتي', () {
    testWidgets('فاضية: «مفيش مواعيد النهارده»', (tester) async {
      await pumpAin(tester, start: AinPage.reminders, clock: clock);
      expect(find.text(s.remindersEmpty), findsOneWidget);
    });

    testWidgets('قايمة النهارده بالترتيب، والصف كله زرار بالاسم والميعاد، ولما يدوس بيتقري', (tester) async {
      final handle = tester.ensureSemantics();
      final h = await pumpAin(tester, clock: clock);
      await h.reminders.add(name: 'دوا الضغط', hour: 21, minute: 0, repeat: ReminderRepeat.daily);
      await h.reminders.add(name: 'دوا السكر', hour: 9, minute: 0, repeat: ReminderRepeat.daily);
      await tapKey(tester, 'tab-reminders');

      final first = tester.getSemantics(find.byKey(const Key('reminder-0'))).getSemanticsData();
      expect(first.label, 'دوا السكر');
      expect(first.value, clockText(s, 9, 0));
      expect(tester.getSemantics(find.byKey(const Key('reminder-1'))).getSemanticsData().label, 'دوا الضغط');
      expectAllLabelled(tester);

      await tapKey(tester, 'reminder-1');
      expect(h.speaker.said.last, s.reminderUpcoming('دوا الضغط', clockText(s, 21, 0), clockText(s, 19, 0), s.durationHours('2')));
      await tapKey(tester, 'reminder-0');
      expect(h.speaker.said.last, s.reminderPassed('دوا السكر', clockText(s, 9, 0), s.durationHours('10')));
      handle.dispose();
    });
  });

  group('التعديل والمسح من «للعيلة»', () {
    Future<Harness> openManage(WidgetTester tester) async {
      final h = await pumpAin(tester, start: AinPage.settings, clock: clock);
      await h.reminders.add(name: 'دوا الضغط', hour: 21, minute: 0, repeat: ReminderRepeat.daily);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('family-manage-reminders')), 200, scrollable: find.byType(Scrollable).first);
      await tapKey(tester, 'family-manage-reminders');
      return h;
    }

    testWidgets('القايمة فيها كل التذكيرات، والصف بيفتح التعديل، والرجوع خطوة خطوة', (tester) async {
      final handle = tester.ensureSemantics();
      final h = await openManage(tester);
      expect(h.nav.page, AinPage.manageReminders);
      final row = tester.getSemantics(find.byKey(const Key('manage-1'))).getSemanticsData();
      expect(row.label, 'دوا الضغط');
      expect(row.value, s.reminderDetails(clockText(s, 21, 0), s.repeatDaily));
      expectAllLabelled(tester);

      await tapKey(tester, 'manage-1');
      expect(h.nav.page, AinPage.editReminder);
      expect(find.text(s.editReminderTitle), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('add-name'))).controller!.text, 'دوا الضغط');
      await pressBack(tester);
      expect(h.nav.page, AinPage.manageReminders);
      await pressBack(tester);
      expect(h.nav.page, AinPage.settings);
      handle.dispose();
    });

    testWidgets('التعديل بيتحفظ ويتجدول من الأول', (tester) async {
      final h = await openManage(tester);
      await tapKey(tester, 'manage-1');
      await tester.enterText(find.byKey(const Key('add-name')), 'دوا الضغط الصبح');
      await tester.ensureVisible(find.byKey(const Key('add-save')));
      await tapKey(tester, 'add-save');
      expect(h.reminders.reminders.single.name, 'دوا الضغط الصبح');
      expect(h.reminders.reminders, hasLength(1));
      expect(h.alarms.scheduled[1]!.title, 'دوا الضغط الصبح');
    });

    testWidgets('المسح محتاج تأكيد: «لأ» مابيمسحش، «أيوه، امسح» بيمسح ويرجع للقايمة', (tester) async {
      final handle = tester.ensureSemantics();
      final h = await openManage(tester);
      await tapKey(tester, 'manage-1');
      Future<void> tapScrolled(String key) async {
        await tester.scrollUntilVisible(find.byKey(Key(key)), 200, scrollable: find.byType(Scrollable).first);
        // لازم الزرار كله يبان، مش طرفه بس، عشان الضغطة تيجي في نصه.
        await tester.ensureVisible(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        await tapKey(tester, key);
      }

      await tapScrolled('edit-delete');
      expect(find.text(s.deleteConfirm('دوا الضغط')), findsOneWidget);
      expectAllLabelled(tester);
      await tapScrolled('edit-delete-no');
      expect(h.reminders.reminders, hasLength(1));

      await tapScrolled('edit-delete');
      await tapScrolled('edit-delete-yes');
      expect(h.reminders.reminders, isEmpty);
      expect(h.alarms.scheduled, isEmpty);
      expect(h.nav.page, AinPage.manageReminders);
      expect(find.text(s.noReminders), findsOneWidget);
      expect(h.speaker.said.last, s.reminderDeleted);
      handle.dispose();
    });
  });

  group('ReminderService', () {
    late FakeAlarms alarms;
    late ReminderService service;

    setUp(() async {
      alarms = FakeAlarms();
      service = ReminderService(
        repository: ReminderRepository(MemoryStore()),
        alarms: alarms,
        settings: realReminderSettings(),
        strings: s,
        speaker: FakeSpeaker(),
        clock: clock,
      );
      await service.start(onAlert: (_) {});
    });

    test('المسح بيلغي الرنّة والتأجيل', () async {
      await service.add(name: 'a', hour: 21, minute: 0, repeat: ReminderRepeat.daily);
      await service.snooze(1);
      await service.delete(1);
      expect(alarms.scheduled, isEmpty);
      expect(service.reminders, isEmpty);
    });

    test('التعديل لـ«مرة واحدة» بياخد ميعاد جديد', () async {
      await service.add(name: 'a', hour: 21, minute: 0, repeat: ReminderRepeat.daily);
      await service.update(id: 1, name: 'a', hour: 8, minute: 0, repeat: ReminderRepeat.once);
      expect(service.reminders.single.onceAt, DateTime(2026, 11, 11, 8));
      expect(alarms.scheduled[1]!.daily, isFalse);
    });
  });
}
