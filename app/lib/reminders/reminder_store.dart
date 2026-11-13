import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'reminder.dart';

/// محوّل التخزين على الموبايل، عشان الاختبارات تستخدم نسخة في الذاكرة.
abstract class KeyValueStore {
  Future<String?> read(String key);
  Future<void> save(String key, String value);
}

/// التخزين الحقيقي: SharedPreferences (جوه التطبيق بس، مابيخرجش من الموبايل).
class SharedPrefsStore implements KeyValueStore {
  @override
  Future<String?> read(String key) async => (await SharedPreferences.getInstance()).getString(key);

  @override
  Future<void> save(String key, String value) async {
    await (await SharedPreferences.getInstance()).setString(key, value);
  }
}

/// كل التذكيرات وسجل «خدته»، في مفتاح واحد.
class ReminderRepository {
  ReminderRepository(this.store, {this.maxLog = 200});

  final KeyValueStore store;
  final int maxLog;

  static const key = 'reminders.v1';

  List<Reminder> reminders = [];
  List<ReminderConfirmation> log = [];

  /// «فكّرني بعد ربع ساعة» اللي لسه مارنّتش: رقم التذكير ← الميعاد. محفوظة عشان ماتضيعش لو التطبيق
  /// اتفتح تاني (إعادة الجدولة بتلغي كل الرنّات وتجدولها من الأول).
  Map<int, DateTime> snoozes = {};

  Future<void> load() async {
    final raw = await store.read(key);
    if (raw == null) return;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      reminders = [for (final r in json['reminders'] as List? ?? const []) Reminder.fromJson(r as Map<String, dynamic>)];
      log = [for (final c in json['log'] as List? ?? const []) ReminderConfirmation.fromJson(c as Map<String, dynamic>)];
      snoozes = {
        for (final e in (json['snoozes'] as Map<String, dynamic>? ?? const {}).entries)
          int.parse(e.key): DateTime.parse(e.value as String),
      };
    } on Object {
      // ملف بايظ: نبدأ فاضي بدل ما التطبيق يقع.
      reminders = [];
      log = [];
      snoozes = {};
    }
  }

  Future<void> persist() async {
    if (log.length > maxLog) log = log.sublist(log.length - maxLog);
    await store.save(
      key,
      jsonEncode({
        'reminders': [for (final r in reminders) r.toJson()],
        'log': [for (final c in log) c.toJson()],
        'snoozes': {for (final e in snoozes.entries) '${e.key}': e.value.toIso8601String()},
      }),
    );
  }

  int nextId() => reminders.fold(0, (max, r) => r.id > max ? r.id : max) + 1;

  Reminder? byId(int id) {
    for (final r in reminders) {
      if (r.id == id) return r;
    }
    return null;
  }
}
