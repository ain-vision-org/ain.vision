import '../l10n/app_localizations.dart';
import 'reminder.dart';

/// تذكير بيرن النهارده، والساعة اللي بيرن فيها.
typedef TodayReminder = ({Reminder reminder, DateTime at});

/// تذكيرات النهارده بالترتيب (UC-11): الشغالة كل يوم، و«مرة واحدة» اللي ميعادها النهارده.
List<TodayReminder> todayReminders(List<Reminder> reminders, DateTime now) {
  final items = <TodayReminder>[];
  for (final r in reminders) {
    if (!r.enabled) continue;
    final once = r.onceAt;
    if (r.repeat == ReminderRepeat.once) {
      if (once != null && once.year == now.year && once.month == now.month && once.day == now.day) {
        items.add((reminder: r, at: once));
      }
      continue;
    }
    items.add((reminder: r, at: DateTime(now.year, now.month, now.day, r.hour, r.minute)));
  }
  items.sort((a, b) => a.at.compareTo(b.at));
  return items;
}

/// الساعة بالكلام: «9 بالليل»، «10:30 الصبح». بالجمل المحفوظة في T09؛ دلوقتي صوت الموبايل بيقرا الأرقام.
String clockText(AppStrings s, int hour, int minute) {
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  final time = minute == 0 ? '$h12' : '$h12:${minute.toString().padLeft(2, '0')}';
  final String period;
  if (hour >= 4 && hour < 12) {
    period = s.periodMorning;
  } else if (hour >= 12 && hour < 16) {
    period = s.periodNoon;
  } else if (hour >= 16 && hour < 19) {
    period = s.periodAfternoon;
  } else {
    period = s.periodNight;
  }
  return s.clockTime(time, period);
}

/// مدة بالكلام: «ساعتين» بقت «2 ساعة»، «20 دقيقة»، «1 ساعة و5 دقيقة» (صياغة الأرقام بالمصري في T09).
/// بتتقرّب لأقرب دقيقة، وأقل حاجة دقيقة.
String durationText(AppStrings s, Duration d) {
  var minutes = (d.inSeconds / 60).round();
  if (minutes < 1) minutes = 1;
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return s.durationMinutes('$m');
  if (m == 0) return s.durationHours('$h');
  return s.durationHoursMinutes('$h', '$m');
}

/// الجملة اللي بتتقال لما يدوس على صف في «تذكيراتي» (UC-11، 08-voice).
String reminderSentence(AppStrings s, TodayReminder item, DateTime now) {
  final r = item.reminder;
  final time = clockText(s, item.at.hour, item.at.minute);
  if (item.at.isAfter(now)) {
    return s.reminderUpcoming(r.name, time, clockText(s, now.hour, now.minute), durationText(s, item.at.difference(now)));
  }
  return s.reminderPassed(r.name, time, durationText(s, now.difference(item.at)));
}
