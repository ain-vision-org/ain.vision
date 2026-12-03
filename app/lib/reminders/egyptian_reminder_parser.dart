import '../l10n/app_localizations.dart';
import 'reminder.dart';

/// A small, explicit Egyptian-Arabic command grammar. No model, network, or
/// hidden actions. Ambiguous times are deliberately rejected, never guessed.
class ParsedReminder {
  const ParsedReminder({
    required this.name,
    required this.hour,
    required this.minute,
    required this.repeat,
  });

  final String name;
  final int hour;
  final int minute;
  final ReminderRepeat repeat;

  String confirmation(AppStrings s) {
    final h = hour % 12 == 0 ? 12 : hour % 12;
    final mm = minute == 0 ? '' : ':${minute.toString().padLeft(2, '0')}';
    final when = hour >= 12 ? s.voicePm : s.voiceAm;
    final recurring = repeat == ReminderRepeat.daily ? s.voiceDaily : s.voiceOnce;
    return s.voiceConfirmation(name, '$h$mm', when, recurring);
  }
}

class EgyptianReminderParser {
  static final _hourWords = <String, int>{
    'واحد': 1, 'واحده': 1, 'اولى': 1,
    'اتنين': 2, 'اثنين': 2, 'تنين': 2,
    'تلاته': 3, 'ثلاثه': 3, 'اربعه': 4,
    'خمسه': 5, 'سته': 6, 'سبعه': 7,
    'تمانيه': 8, 'ثمانيه': 8, 'تسعه': 9,
    'عشره': 10, 'حداشر': 11, 'احداشر': 11,
    'اتناشر': 12, 'اثناشر': 12,
  };

  /// Explicit morning/evening is required for 1-12. Unknown phrases are null.
  static ParsedReminder? parse(String input) {
    // For Arabic digits, use the original input instead of silently changing
    // the user's requested hour.
    final western = input.replaceAllMapped(
      RegExp(r'[٠-٩]'),
      (m) => '${ '٠١٢٣٤٥٦٧٨٩'.indexOf(m.group(0)!) }',
    );
    final text = western
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
        .replaceAll('أ', 'ا').replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا').replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه').replaceAll('،', ' ')
        .replaceAll(RegExp(r'\s+'), ' ').trim();

    if (text.isEmpty) return null;
    if (RegExp(r'(?:^|\s)(بكره|بكرا|بعد بكره|الاسبوع|الجمعه|السبت|الاحد|الاتنين|الثلاثاء|الاربعاء|الخميس)(?:\s|$)').hasMatch(text)) {
      // A one-off reminder for a specific day needs calendar/date support.
      return null;
    }
    final command = RegExp(r'^(?:فكرني|ذكرني|نبهني|عايزك تفكرني)\s+(.+)$').firstMatch(text);
    if (command == null) return null;
    final body = command.group(1)!;
    final time = RegExp(r'(?:الساعه|ساعه)\s+(\d{1,2}|[\u0621-\u064A]+)(?:\s+(ونص|وربع|الا\s+ربع))?').firstMatch(body);
    if (time == null) return null;
    var hour = int.tryParse(time.group(1)!) ?? _hourWords[time.group(1)!];
    if (hour == null || hour > 23 || hour < 0) return null;

    final after = body.substring(time.end);
    final morning = RegExp(r'(?:الصبح|صباحا|الفجر)').hasMatch(after);
    final night = RegExp(r'(?:بالليل|الليل)').hasMatch(after);
    final evening = RegExp(r'(?:بالليل|الليل|المسا|مساء|بالضهر|الضهر|العصر)').hasMatch(after);
    if (morning == evening && hour <= 12) return null;
    if (hour > 12 && (morning || evening)) return null;
    if (hour == 0 && (morning || evening)) return null;
    if (hour <= 12) {
      if ((night && (hour == 12 || hour <= 4)) || (morning && hour == 12)) {
        hour = hour == 12 ? 0 : hour;
      } else if (evening && hour < 12) {
        hour += 12;
      }
    }
    var minute = 0;
    final fraction = time.group(2);
    if (fraction == 'ونص') minute = 30;
    if (fraction == 'وربع') minute = 15;
    if (fraction?.contains('ربع') == true && fraction!.startsWith('الا')) {
      minute = 45;
      hour = (hour + 23) % 24;
    }
    final rawName = body.substring(0, time.start).trim()
        .replaceFirst(RegExp(r'^(اخد|اخذ)\s+'), 'اخد ');
    if (rawName.length < 2 || rawName.length > 80) return null;
    if (RegExp(r'(?:كل\s+اسبوع|كل\s+شهر|كل\s+ساعه)').hasMatch(after)) return null;
    final repeat = RegExp(r'(?:كل\s+يوم|يوميا|يومي)').hasMatch(after)
        ? ReminderRepeat.daily : ReminderRepeat.once;
    return ParsedReminder(name: rawName, hour: hour, minute: minute, repeat: repeat);
  }
}
