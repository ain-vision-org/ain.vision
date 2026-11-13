import 'package:flutter/foundation.dart';

/// التكرار (09-data-privacy 12.3). «أيام معينة» لسه: بتتضاف لما تتطلب.
enum ReminderRepeat { once, daily }

/// تذكير محفوظ على الموبايل بس (قرار 9، NFR-06). شكل البيانات من 09-data-privacy جزء 12.3.
@immutable
class Reminder {
  const Reminder({
    required this.id,
    required this.name,
    required this.hour,
    required this.minute,
    this.repeat = ReminderRepeat.daily,
    this.enabled = true,
    this.onceAt,
  });

  final int id;
  final String name;
  final int hour;
  final int minute;
  final ReminderRepeat repeat;

  /// «شغال؟». تذكير «مرة واحدة» بيتقفل بعد «خدته».
  final bool enabled;

  /// تذكير «مرة واحدة»: الميعاد بالظبط (اليوم والساعة)، عشان مايرنّش تاني بكرة لو عدّى.
  final DateTime? onceAt;

  Reminder copyWith({String? name, int? hour, int? minute, ReminderRepeat? repeat, bool? enabled}) => Reminder(
    id: id,
    name: name ?? this.name,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    repeat: repeat ?? this.repeat,
    enabled: enabled ?? this.enabled,
    onceAt: onceAt,
  );

  /// الرنّة الجاية، أو null لو مفيش (مقفول، أو «مرة واحدة» وميعاده عدّى).
  DateTime? nextRing(DateTime now) {
    if (!enabled) return null;
    final once = onceAt;
    if (repeat == ReminderRepeat.once && once != null) return once.isAfter(now) ? once : null;
    return nextAt(now);
  }

  /// أول ميعاد جاي بالتوقيت المحلي للموبايل (11-edge-cases: تغيير الساعة أو المنطقة).
  /// لو الميعاد النهارده عدّى (أو هو دلوقتي بالظبط): بكرة.
  DateTime nextAt(DateTime now) {
    var at = DateTime(now.year, now.month, now.day, hour, minute);
    if (!at.isAfter(now)) at = DateTime(now.year, now.month, now.day + 1, hour, minute);
    return at;
  }

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'hour': hour,
    'minute': minute,
    'repeat': repeat.name,
    'enabled': enabled,
    if (onceAt != null) 'once_at': onceAt!.toIso8601String(),
  };

  static Reminder fromJson(Map<String, dynamic> json) => Reminder(
    id: json['id'] as int,
    name: json['name'] as String,
    hour: json['hour'] as int,
    minute: json['minute'] as int,
    repeat: ReminderRepeat.values.firstWhere((r) => r.name == json['repeat'], orElse: () => ReminderRepeat.daily),
    enabled: json['enabled'] as bool? ?? true,
    onceAt: json['once_at'] == null ? null : DateTime.parse(json['once_at'] as String),
  );

  @override
  bool operator ==(Object other) =>
      other is Reminder &&
      other.id == id &&
      other.name == name &&
      other.hour == hour &&
      other.minute == minute &&
      other.repeat == repeat &&
      other.enabled == enabled &&
      other.onceAt == onceAt;

  @override
  int get hashCode => Object.hash(id, name, hour, minute, repeat, enabled, onceAt);
}

/// سطر في سجل التأكيدات: «خدته الساعة 21:03» (12.3).
@immutable
class ReminderConfirmation {
  const ReminderConfirmation({required this.reminderId, required this.at});

  final int reminderId;
  final DateTime at;

  Map<String, Object> toJson() => {'id': reminderId, 'at': at.toIso8601String()};

  static ReminderConfirmation fromJson(Map<String, dynamic> json) =>
      ReminderConfirmation(reminderId: json['id'] as int, at: DateTime.parse(json['at'] as String));
}
