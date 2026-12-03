import 'package:flutter_test/flutter_test.dart';
import 'package:ain/reminders/egyptian_reminder_parser.dart';
import 'package:ain/reminders/reminder.dart';

void main() {
  test('Egyptian daily medicine reminder at night', () {
    final r = EgyptianReminderParser.parse('فكرني اخد الدوا الساعة تسعة بالليل كل يوم');
    expect(r, isNotNull);
    expect(r!.hour, 21);
    expect(r.minute, 0);
    expect(r.name, 'اخد الدوا');
    expect(r.repeat, ReminderRepeat.daily);
  });

  test('Arabic numerals and half hour in the morning', () {
    final r = EgyptianReminderParser.parse('نبهني اشرب مياه الساعة ٧ ونص الصبح');
    expect(r?.hour, 7);
    expect(r?.minute, 30);
    expect(r?.repeat, ReminderRepeat.once);
  });

  test('quarter to hour respects PM', () {
    final r = EgyptianReminderParser.parse('فكرني بالمعاد الساعة تسعه الا ربع بالليل');
    expect(r?.hour, 20);
    expect(r?.minute, 45);
  });

  test('Egyptian midnight and one in the night are AM', () {
    expect(EgyptianReminderParser.parse('فكرني الدوا الساعة 12 بالليل')?.hour, 0);
    expect(EgyptianReminderParser.parse('فكرني الدوا الساعة 1 بالليل')?.hour, 1);
    expect(EgyptianReminderParser.parse('فكرني الدوا الساعة 12 الضهر')?.hour, 12);
  });

  test('no guesses for ambiguous time', () {
    expect(EgyptianReminderParser.parse('فكرني اخد دوا الساعة تسعه'), isNull);
    expect(EgyptianReminderParser.parse('فكرني اخد دوا بكرا الساعة 9 بالليل'), isNull);
    expect(EgyptianReminderParser.parse('فكرني اخد دوا الساعة 99 بالليل'), isNull);
    expect(EgyptianReminderParser.parse('ايه اللي قدامي'), isNull);
  });
}
