// T13: الحفظ، والجدولة، وإعادة الجدولة، و«خدته» و«فكّرني بعد ربع ساعة» — من غير موبايل.
import 'dart:convert';
import 'dart:io';

import 'package:ain/navigation/app_nav.dart';
import 'package:ain/reminders/alarm_adapter.dart';
import 'package:ain/reminders/reminder.dart';
import 'package:ain/reminders/reminder_service.dart';
import 'package:ain/reminders/reminder_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart' show s;
import 'fakes.dart';

void main() {
  // الساعة 8 الصبح يوم 10 نوفمبر 2026.
  var now = DateTime(2026, 11, 10, 8, 0);
  late MemoryStore store;
  late FakeAlarms alarms;
  late FakeSpeaker speaker;
  late List<ReminderAlert> shown;

  ReminderService make({AlarmPermissions granted = AlarmPermissions.granted}) {
    alarms = FakeAlarms(granted: granted);
    speaker = FakeSpeaker();
    return ReminderService(
      repository: ReminderRepository(store, maxLog: 3),
      alarms: alarms,
      settings: realReminderSettings(),
      strings: s,
      speaker: speaker,
      clock: () => now,
    );
  }

  Future<ReminderService> started({AlarmPermissions granted = AlarmPermissions.granted}) async {
    final service = make(granted: granted);
    await service.start(onAlert: shown.add);
    return service;
  }

  setUp(() {
    now = DateTime(2026, 11, 10, 8, 0);
    store = MemoryStore();
    shown = [];
  });

  group('Reminder', () {
    const r = Reminder(id: 1, name: 'دوا الضغط', hour: 21, minute: 0);

    test('الميعاد الجاي: النهارده لو لسه، وبكرة لو عدّى أو دلوقتي بالظبط', () {
      expect(r.nextAt(DateTime(2026, 11, 10, 8)), DateTime(2026, 11, 10, 21));
      expect(r.nextAt(DateTime(2026, 11, 10, 21)), DateTime(2026, 11, 11, 21));
      expect(r.nextAt(DateTime(2026, 11, 10, 22)), DateTime(2026, 11, 11, 21));
      // آخر الشهر.
      expect(r.nextAt(DateTime(2026, 11, 30, 22)), DateTime(2026, 12, 1, 21));
    });

    test('«مرة واحدة» ميعاده عدّى أو مقفول: مفيش رنّة', () {
      final once = Reminder(
        id: 2,
        name: 'ميعاد الدكتور',
        hour: 10,
        minute: 30,
        repeat: ReminderRepeat.once,
        onceAt: DateTime(2026, 11, 10, 10, 30),
      );
      expect(once.nextRing(DateTime(2026, 11, 10, 8)), DateTime(2026, 11, 10, 10, 30));
      expect(once.nextRing(DateTime(2026, 11, 10, 11)), isNull);
      expect(r.copyWith(enabled: false).nextRing(DateTime(2026, 11, 10, 8)), isNull);
    });

    test('JSON رايح جاي', () {
      final once = Reminder(
        id: 3,
        name: 'x',
        hour: 1,
        minute: 2,
        repeat: ReminderRepeat.once,
        enabled: false,
        onceAt: DateTime(2026, 1, 2, 1, 2),
      );
      for (final x in [r, once]) {
        expect(Reminder.fromJson(jsonDecode(jsonEncode(x.toJson())) as Map<String, dynamic>), x);
      }
    });
  });

  group('الحفظ', () {
    test('الإضافة بتتحفظ، وبتفضل بعد ما التطبيق يتقفل ويتفتح', () async {
      final service = await started();
      await service.add(name: '  دوا الضغط ', hour: 21, minute: 0, repeat: ReminderRepeat.daily);
      expect(service.reminders.single.name, 'دوا الضغط');

      final again = await started();
      expect(again.reminders.single.name, 'دوا الضغط');
      expect(again.reminders.single.hour, 21);
    });

    test('أرقام التذكيرات مابتتكررش', () async {
      final service = await started();
      await service.add(name: 'a', hour: 9, minute: 0, repeat: ReminderRepeat.daily);
      await service.add(name: 'b', hour: 10, minute: 0, repeat: ReminderRepeat.daily);
      expect(service.reminders.map((r) => r.id), [1, 2]);
    });

    test('ملف بايظ: التطبيق مابيقعش وبيبدأ فاضي', () async {
      await store.save(ReminderRepository.key, '{بايظ');
      final service = await started();
      expect(service.reminders, isEmpty);
    });

    test('سجل «خدته» على قد الحد اللي في الإعدادات', () async {
      final service = await started();
      await service.add(name: 'a', hour: 9, minute: 0, repeat: ReminderRepeat.daily);
      for (var i = 0; i < 5; i++) {
        await service.taken(1);
      }
      final again = await started();
      expect(again.log, hasLength(3));
    });

    test('مفيش حاجة من التذكيرات بتتخزن برّه المفتاح بتاعها', () async {
      final service = await started();
      await service.add(name: 'a', hour: 9, minute: 0, repeat: ReminderRepeat.daily);
      expect(store.values.keys, [ReminderRepository.key]);
    });
  });

  group('الجدولة', () {
    test('كل يوم: بتتجدول على الميعاد الجاي وبتتكرر يوميًا', () async {
      final service = await started();
      await service.add(name: 'دوا الضغط', hour: 21, minute: 0, repeat: ReminderRepeat.daily);
      final alarm = alarms.scheduled[1]!;
      expect(alarm.at, DateTime(2026, 11, 10, 21));
      expect(alarm.daily, isTrue);
      expect(alarm.title, 'دوا الضغط');
    });

    test('مرة واحدة: ميعاده عدّى النهارده ← بكرة، ومش بيتكرر', () async {
      final service = await started();
      await service.add(name: 'ميعاد الدكتور', hour: 7, minute: 0, repeat: ReminderRepeat.once);
      final alarm = alarms.scheduled[1]!;
      expect(alarm.at, DateTime(2026, 11, 11, 7));
      expect(alarm.daily, isFalse);
    });

    test('إعادة الجدولة لما التطبيق يفتح (وبعد إعادة تشغيل الموبايل): كل التذكيرات الشغالة بس', () async {
      final service = await started();
      await service.add(name: 'a', hour: 21, minute: 0, repeat: ReminderRepeat.daily);
      await service.add(name: 'b', hour: 10, minute: 0, repeat: ReminderRepeat.once);
      await service.taken(2); // «مرة واحدة» بيتقفل بعد «خدته».

      now = DateTime(2026, 11, 12, 22, 0);
      final again = await started();
      expect(alarms.cancelAllCalls, 1);
      expect(alarms.scheduled.keys, [1]);
      expect(alarms.scheduled[1]!.at, DateTime(2026, 11, 13, 21));
      expect(again.reminders, hasLength(2));
    });

    test('«مرة واحدة» ميعاده عدّى والتطبيق اتقفل: مابيرنّش تاني', () async {
      final service = await started();
      await service.add(name: 'b', hour: 10, minute: 0, repeat: ReminderRepeat.once);
      now = DateTime(2026, 11, 10, 11, 0);
      await started();
      expect(alarms.scheduled, isEmpty);
    });

    test('الإذن بيتطلب بعد «احفظ» بس، والحالة بترجع للشاشة', () async {
      final service = await started(
        granted: const AlarmPermissions(notifications: false, exactAlarms: true),
      );
      expect(alarms.requestCalls, 0);
      final result = await service.add(name: 'a', hour: 9, minute: 0, repeat: ReminderRepeat.daily);
      expect(alarms.requestCalls, 1);
      expect(result.notifications, isFalse);
      // بيتجدول برضه، عشان لو الإذن اتفتح بعدين يرن.
      expect(alarms.scheduled, contains(1));
    });
  });

  group('الرنّة', () {
    test('ضغطة على التذكير: صفحة التذكير، وبيقول اسمه', () async {
      final service = await started();
      await service.add(name: 'دوا الضغط', hour: 21, minute: 0, repeat: ReminderRepeat.daily);
      await service.handleTap(AlarmTap(payload: alarms.scheduled[1]!.payload));
      expect(shown.single.id, 1);
      expect(shown.single.name, 'دوا الضغط');
      expect(shown.single.time.hour, 21);
      expect(speaker.said, [s.reminderNow('دوا الضغط')]);
    });

    test('التطبيق اتفتح من التذكير: الصفحة بتظهر على طول', () async {
      final first = await started();
      await first.add(name: 'دوا السكر', hour: 9, minute: 0, repeat: ReminderRepeat.daily);
      final payload = alarms.scheduled[1]!.payload;

      final service = make();
      alarms.launch = AlarmTap(payload: payload);
      await service.start(onAlert: shown.add);
      expect(shown.single.name, 'دوا السكر');
    });

    test('«خدته» من زرار الإشعار: يتسجل بالوقت، ومفيش صفحة', () async {
      final service = await started();
      await service.add(name: 'a', hour: 9, minute: 0, repeat: ReminderRepeat.daily);
      now = DateTime(2026, 11, 10, 9, 3);
      await service.handleTap(AlarmTap(payload: alarms.scheduled[1]!.payload, action: AlarmActions.taken));
      expect(service.log.single.reminderId, 1);
      expect(service.log.single.at, DateTime(2026, 11, 10, 9, 3));
      expect(shown, isEmpty);
      // التذكير اليومي يفضل شغال.
      expect(service.reminders.single.enabled, isTrue);
      expect(alarms.scheduled, contains(1));
    });

    test('«فكّرني بعد ربع ساعة»: رنّة واحدة بعد المدة اللي في reminders.json، والأصلية زي ما هي', () async {
      final service = await started();
      await service.add(name: 'a', hour: 9, minute: 0, repeat: ReminderRepeat.daily);
      now = DateTime(2026, 11, 10, 9, 0);
      await service.handleTap(AlarmTap(payload: alarms.scheduled[1]!.payload, action: AlarmActions.snooze));
      final snooze = alarms.scheduled[1 + ReminderService.snoozeOffset]!;
      expect(snooze.at, DateTime(2026, 11, 10, 9, 15));
      expect(snooze.daily, isFalse);
      expect(alarms.scheduled, contains(1));

      // «خدته» بعد التأجيل بيلغي التأجيل.
      await service.taken(1);
      expect(alarms.scheduled, isNot(contains(1 + ReminderService.snoozeOffset)));
    });

    test('التأجيل محفوظ: لو التطبيق اتفتح تاني قبل ما يرن، بيتجدول تاني', () async {
      final service = await started();
      await service.add(name: 'a', hour: 9, minute: 0, repeat: ReminderRepeat.once);
      now = DateTime(2026, 11, 10, 9, 0);
      await service.snooze(1);

      now = DateTime(2026, 11, 10, 9, 5);
      await started();
      final snooze = alarms.scheduled[1 + ReminderService.snoozeOffset]!;
      expect(snooze.at, DateTime(2026, 11, 10, 9, 15));

      // بعد ميعاده: مابيتجدولش تاني.
      now = DateTime(2026, 11, 10, 9, 20);
      await started();
      expect(alarms.scheduled, isEmpty);
    });

    test('تحذير الإذن: بس لو فيه تذكيرات شغالة', () async {
      final service = await started(granted: const AlarmPermissions(notifications: false, exactAlarms: true));
      expect(service.permissionWarning, isNull);
      await service.add(name: 'a', hour: 9, minute: 0, repeat: ReminderRepeat.daily);
      expect(service.permissionWarning, s.notificationsDenied);
    });

    test('ضغطة على تذكير اتمسح أو payload غريب: مفيش حاجة', () async {
      final service = await started();
      await service.handleTap(const AlarmTap(payload: '{"id": 99}'));
      await service.handleTap(const AlarmTap(payload: 'مش json'));
      await service.handleTap(const AlarmTap(payload: null));
      expect(shown, isEmpty);
    });
  });

  test('ربع ساعة التأجيل في reminders.json', () {
    final json = jsonDecode(File('assets/config/reminders.json').readAsStringSync()) as Map<String, dynamic>;
    expect(json['snooze_minutes'], 15);
    expect(realReminderSettings().snooze, const Duration(minutes: 15));
  });

  test('الملف متسجّل في pubspec.yaml عشان يدخل في الـ APK', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('assets/config/reminders.json'));
  });
}
