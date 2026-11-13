import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show TimeOfDay;

import '../l10n/app_localizations.dart';
import '../navigation/app_nav.dart';
import '../speech/speaker.dart';
import 'alarm_adapter.dart';
import 'reminder.dart';
import 'reminder_phrases.dart';
import 'reminder_settings.dart';
import 'reminder_store.dart';

/// منطق التذكيرات (T13)، منفصل عن الشاشة والإشعارات عشان يتختبر من غير موبايل:
/// الحفظ، والجدولة، وإعادة الجدولة (كل ما التطبيق يفتح، وبعد إعادة تشغيل الموبايل من الإشعارات نفسها)،
/// و«خدته» و«فكّرني بعد ربع ساعة».
class ReminderService extends ChangeNotifier {
  ReminderService({
    required this.repository,
    required this.alarms,
    required this.settings,
    required this.strings,
    required this.speaker,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ReminderRepository repository;
  final AlarmScheduler alarms;
  final ReminderSettings settings;
  final AppStrings strings;
  final Speaker speaker;
  final DateTime Function() _clock;

  /// رقم إشعار «فكّرني بعد ربع ساعة» = رقم التذكير + ده (عشان مايلغيش الرنّة الأصلية).
  static const snoozeOffset = 1000000;

  void Function(ReminderAlert alert)? _onAlert;

  List<Reminder> get reminders => List.unmodifiable(repository.reminders);
  List<ReminderConfirmation> get log => List.unmodifiable(repository.log);

  /// حالة الأذونات من آخر مرة اتشافت (أول ما التطبيق يفتح، وبعد كل إضافة).
  AlarmPermissions? get permissions => _permissions;
  AlarmPermissions? _permissions;

  /// التحذير اللي يظهر في «للعيلة» لو فيه تذكيرات شغالة والإذن مقفول (11-edge-cases).
  /// null لو مفيش مشكلة.
  String? get permissionWarning {
    final p = _permissions;
    if (p == null || !repository.reminders.any((r) => r.enabled)) return null;
    if (!p.notifications) return strings.notificationsDenied;
    if (!p.exactAlarms) return strings.exactAlarmsDenied;
    return null;
  }

  /// أول ما التطبيق يفتح: يحمّل التذكيرات ويجدولها تاني، ولو التطبيق اتفتح من تذكير يعرض صفحته.
  Future<void> start({required void Function(ReminderAlert alert) onAlert}) async {
    _onAlert = onAlert;
    await alarms.init(handleTap);
    await repository.load();
    _permissions = await alarms.permissions();
    await reschedule();
    final tap = await alarms.launchTap();
    if (tap != null) await handleTap(tap);
    notifyListeners();
  }

  /// بيلغي كل الرنّات ويجدول كل تذكير شغال من الأول (FR-29).
  Future<void> reschedule() async {
    await alarms.cancelAll();
    final now = _clock();
    for (final r in repository.reminders) {
      await _schedule(r);
    }
    // التأجيلات اللي لسه مارنّتش ترجع، واللي عدّت تتشال.
    repository.snoozes.removeWhere((id, at) => !at.isAfter(now) || repository.byId(id) == null);
    for (final e in repository.snoozes.entries) {
      await _scheduleSnooze(repository.byId(e.key)!, e.value);
    }
  }

  /// إضافة تذكير بالضغط من «للعيلة». بيرجّع حالة الأذونات عشان الشاشة تشرح لو حاجة مقفولة.
  Future<AlarmPermissions> add({
    required String name,
    required int hour,
    required int minute,
    required ReminderRepeat repeat,
  }) async {
    final draft = Reminder(id: repository.nextId(), name: name.trim(), hour: hour, minute: minute, repeat: repeat);
    final reminder = repeat == ReminderRepeat.once
        ? Reminder(
            id: draft.id,
            name: draft.name,
            hour: hour,
            minute: minute,
            repeat: repeat,
            onceAt: draft.nextAt(_clock()),
          )
        : draft;
    repository.reminders = [...repository.reminders, reminder];
    await repository.persist();
    notifyListeners();
    // طلب الإذن هنا بعد ضغطة «احفظ» (مش لوحده)، والجدولة بعده.
    final permissions = _permissions = await alarms.requestPermissions();
    await _schedule(reminder);
    notifyListeners();
    return permissions;
  }

  /// ضغطة على تذكير أو على زرار فيه.
  Future<void> handleTap(AlarmTap tap) async {
    final id = _idFrom(tap.payload);
    if (id == null) return;
    final reminder = repository.byId(id);
    if (reminder == null) return;
    switch (tap.action) {
      case AlarmActions.taken:
        await taken(id);
      case AlarmActions.snooze:
        await snooze(id);
      default:
        _onAlert?.call(ReminderAlert(id: id, name: reminder.name, time: TimeOfDay(hour: reminder.hour, minute: reminder.minute)));
        // الأولويات: التذكير قبل الفلوس. بالجملة المحفوظة في T09؛ دلوقتي صوت الموبايل.
        await speaker.stop();
        await speaker.say(strings.reminderNow(reminder.name));
    }
  }

  /// «خدته»: يتسجل، وتذكير «مرة واحدة» بيتقفل.
  Future<void> taken(int id) async {
    final reminder = repository.byId(id);
    if (reminder == null) return;
    await alarms.cancel(id + snoozeOffset);
    repository.snoozes.remove(id);
    repository.log = [...repository.log, ReminderConfirmation(reminderId: id, at: _clock())];
    if (reminder.repeat == ReminderRepeat.once) {
      repository.reminders = [
        for (final r in repository.reminders) r.id == id ? r.copyWith(enabled: false) : r,
      ];
      await alarms.cancel(id);
    }
    await repository.persist();
    notifyListeners();
  }

  /// «فكّرني بعد ربع ساعة»: رنّة واحدة بعد المدة اللي في reminders.json.
  Future<void> snooze(int id) async {
    final reminder = repository.byId(id);
    if (reminder == null) return;
    final at = _clock().add(settings.snooze);
    repository.snoozes[id] = at;
    await repository.persist();
    await _scheduleSnooze(reminder, at);
  }

  /// تذكيرات النهارده بالترتيب، لـ«تذكيراتي» (T14).
  List<TodayReminder> today() => todayReminders(repository.reminders, _clock());

  /// الصف في «تذكيراتي» اتداس: يقرا الميعاد، والساعة دلوقتي، وفاضل أد إيه أو عدّى من أد إيه (UC-11).
  Future<void> readAloud(TodayReminder item) async {
    await speaker.stop();
    await speaker.say(reminderSentence(strings, item, _clock()));
  }

  /// تعديل من «للعيلة» (T14): الرنّات القديمة بتتلغي وتتجدول من الأول.
  Future<void> update({
    required int id,
    required String name,
    required int hour,
    required int minute,
    required ReminderRepeat repeat,
  }) async {
    final old = repository.byId(id);
    if (old == null) return;
    final draft = Reminder(id: id, name: name.trim(), hour: hour, minute: minute, repeat: repeat);
    final updated = repeat == ReminderRepeat.once
        ? Reminder(id: id, name: draft.name, hour: hour, minute: minute, repeat: repeat, onceAt: draft.nextAt(_clock()))
        : draft;
    repository.reminders = [for (final r in repository.reminders) r.id == id ? updated : r];
    repository.snoozes.remove(id);
    await repository.persist();
    await alarms.cancel(id);
    await alarms.cancel(id + snoozeOffset);
    await _schedule(updated);
    notifyListeners();
  }

  /// مسح بعد التأكيد (UC-11). سجل «خدته» القديم بيفضل زي ما هو.
  Future<void> delete(int id) async {
    repository.reminders = [for (final r in repository.reminders) if (r.id != id) r];
    repository.snoozes.remove(id);
    await repository.persist();
    await alarms.cancel(id);
    await alarms.cancel(id + snoozeOffset);
    notifyListeners();
    // «يتنفّذ ويقول النتيجة» (UC-11): الشاشة بترجع للقايمة، فالنتيجة بتتقال بالصوت.
    await speaker.stop();
    await speaker.say(strings.reminderDeleted);
  }

  /// صفحة التذكير اتقفلت.
  Future<void> alertClosed() => alarms.releaseLockScreen();

  Future<void> _scheduleSnooze(Reminder reminder, DateTime at) => alarms.schedule(
    id: reminder.id + snoozeOffset,
    title: reminder.name,
    body: strings.reminderNow(reminder.name),
    at: at,
    daily: false,
    payload: _payload(reminder.id),
  );

  Future<void> _schedule(Reminder r) async {
    final at = r.nextRing(_clock());
    if (at == null) return;
    await alarms.schedule(
      id: r.id,
      title: r.name,
      body: strings.reminderNow(r.name),
      at: at,
      daily: r.repeat == ReminderRepeat.daily,
      payload: _payload(r.id),
    );
  }

  static String _payload(int id) => jsonEncode({'id': id});

  static int? _idFrom(String? payload) {
    if (payload == null) return null;
    try {
      return (jsonDecode(payload) as Map<String, dynamic>)['id'] as int?;
    } on Object {
      return null;
    }
  }
}
