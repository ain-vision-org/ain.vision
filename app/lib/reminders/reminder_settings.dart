import 'dart:convert';

import 'package:flutter/services.dart';

/// الإعدادات من assets/config/reminders.json (مفيش أرقام متفرقة في الكود).
class ReminderSettings {
  const ReminderSettings({
    required this.snooze,
    required this.maxLogEntries,
    required this.defaultHour,
    required this.defaultMinute,
  });

  /// «فكّرني بعد ربع ساعة».
  final Duration snooze;
  final int maxLogEntries;
  final int defaultHour;
  final int defaultMinute;

  static const asset = 'assets/config/reminders.json';

  factory ReminderSettings.fromJson(Map<String, dynamic> json) => ReminderSettings(
    snooze: Duration(minutes: json['snooze_minutes'] as int),
    maxLogEntries: json['max_log_entries'] as int,
    defaultHour: json['default_hour'] as int,
    defaultMinute: json['default_minute'] as int,
  );

  static Future<ReminderSettings> load() async =>
      ReminderSettings.fromJson(jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>);
}
