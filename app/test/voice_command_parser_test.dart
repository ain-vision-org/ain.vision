import 'package:flutter_test/flutter_test.dart';
import 'package:ain/reminders/voice_command_parser.dart';

void main() {
  test('Egyptian voice commands are deterministic and fail closed', () {
    final cases = <String, VoiceCommandKind>{
      'عندي ايه النهارده': VoiceCommandKind.today,
      'مواعيدي النهاردة': VoiceCommandKind.today,
      'الساعة كام؟': VoiceCommandKind.time,
      'عين بتعمل إيه؟': VoiceCommandKind.help,
      'كرر': VoiceCommandKind.repeat,
      'عيد اللي قلته': VoiceCommandKind.repeat,
      'أبطأ': VoiceCommandKind.slower,
      'اتكلم بالراحة': VoiceCommandKind.slower,
      'أسرع': VoiceCommandKind.faster,
      'اتكلم اسرع': VoiceCommandKind.faster,
      'امسح تذكير الضغط': VoiceCommandKind.delete,
      'احذف ميعاد الدوا': VoiceCommandKind.delete,
      'غير ميعاد الدوا الساعة تسعة بالليل': VoiceCommandKind.edit,
      'عدل تذكير الشرب الساعة 7 الصبح': VoiceCommandKind.edit,
    };
    for (final entry in cases.entries) {
      expect(VoiceCommandParser.parse(entry.key)?.kind, entry.value, reason: entry.key);
    }
  });

  test('Arguments are extracted, not guessed', () {
    expect(VoiceCommandParser.parse('امسح تذكير الضغط')?.argument, 'الضغط');
    expect(
      VoiceCommandParser.parse('غير ميعاد دوا الضغط الساعة تسعة بالليل')?.argument,
      'دوا الضغط الساعه تسعه بالليل',
    );
    expect(VoiceCommandParser.parse('امسح تذكير') ,isNull);
    expect(VoiceCommandParser.parse('غير تذكير'), isNull);
    expect(VoiceCommandParser.parse('إيه اللي قدامي؟'), isNull);
    expect(VoiceCommandParser.parse('هات شاحن'), isNull);
  });
}
