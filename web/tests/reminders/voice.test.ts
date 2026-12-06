import { describe, expect, it } from 'vitest';
import { parseVoiceCommand, type VoiceCommandKind } from '../../src/reminders';

// منقولة من app/test/voice_command_parser_test.dart.
describe('parseVoiceCommand', () => {
  it('Egyptian voice commands are deterministic and fail closed', () => {
    const cases: Record<string, VoiceCommandKind> = {
      'عندي ايه النهارده': 'today',
      'مواعيدي النهاردة': 'today',
      'الساعة كام؟': 'time',
      'عين بتعمل إيه؟': 'help',
      'كرر': 'repeat',
      'عيد اللي قلته': 'repeat',
      'أبطأ': 'slower',
      'اتكلم بالراحة': 'slower',
      'أسرع': 'faster',
      'اتكلم اسرع': 'faster',
      'امسح تذكير الضغط': 'delete',
      'احذف ميعاد الدوا': 'delete',
      'غير ميعاد الدوا الساعة تسعة بالليل': 'edit',
      'عدل تذكير الشرب الساعة 7 الصبح': 'edit',
    };
    for (const [text, kind] of Object.entries(cases)) {
      expect(parseVoiceCommand(text)?.kind, text).toBe(kind);
    }
  });

  it('Arguments are extracted, not guessed', () => {
    expect(parseVoiceCommand('امسح تذكير الضغط')?.argument).toBe('الضغط');
    expect(parseVoiceCommand('غير ميعاد دوا الضغط الساعة تسعة بالليل')?.argument).toBe(
      'دوا الضغط الساعه تسعه بالليل',
    );
    expect(parseVoiceCommand('امسح تذكير')).toBeNull();
    expect(parseVoiceCommand('غير تذكير')).toBeNull();
    expect(parseVoiceCommand('إيه اللي قدامي؟')).toBeNull();
    expect(parseVoiceCommand('هات شاحن')).toBeNull();
  });

  it('simple commands carry no argument; empty input is null', () => {
    expect(parseVoiceCommand('  الساعة   كام ؟ ')).toEqual({ kind: 'time' });
    expect(parseVoiceCommand('')).toBeNull();
    expect(parseVoiceCommand('؟')).toBeNull();
  });
});
