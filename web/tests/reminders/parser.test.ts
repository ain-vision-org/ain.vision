import { describe, expect, it } from 'vitest';
import { parseReminder } from '../../src/reminders';

// منقولة من app/test/egyptian_reminder_parser_test.dart + حالات زيادة.
describe('parseReminder', () => {
  it('Egyptian daily medicine reminder at night', () => {
    const r = parseReminder('فكرني اخد الدوا الساعة تسعة بالليل كل يوم');
    expect(r).toEqual({ name: 'اخد الدوا', hour: 21, minute: 0, repeat: 'daily' });
  });

  it('Arabic numerals and half hour in the morning', () => {
    const r = parseReminder('نبهني اشرب مياه الساعة ٧ ونص الصبح');
    expect(r?.hour).toBe(7);
    expect(r?.minute).toBe(30);
    expect(r?.repeat).toBe('once');
  });

  it('quarter to hour respects PM', () => {
    const r = parseReminder('فكرني بالمعاد الساعة تسعه الا ربع بالليل');
    expect(r?.hour).toBe(20);
    expect(r?.minute).toBe(45);
  });

  it('Egyptian midnight and one in the night are AM', () => {
    expect(parseReminder('فكرني الدوا الساعة 12 بالليل')?.hour).toBe(0);
    expect(parseReminder('فكرني الدوا الساعة 1 بالليل')?.hour).toBe(1);
    expect(parseReminder('فكرني الدوا الساعة 12 الضهر')?.hour).toBe(12);
  });

  it('no guesses for ambiguous time', () => {
    expect(parseReminder('فكرني اخد دوا الساعة تسعه')).toBeNull();
    expect(parseReminder('فكرني اخد دوا بكرا الساعة 9 بالليل')).toBeNull();
    expect(parseReminder('فكرني اخد دوا الساعة 99 بالليل')).toBeNull();
    expect(parseReminder('ايه اللي قدامي')).toBeNull();
  });

  it('midnight and noon', () => {
    expect(parseReminder('فكرني الدوا الساعة ١٢ بالليل')).toMatchObject({ hour: 0, minute: 0 });
    expect(parseReminder('فكرني الدوا الساعة اتناشر الصبح')?.hour).toBe(0);
    expect(parseReminder('فكرني الدوا الساعة 12 الضهر')).toMatchObject({ hour: 12, minute: 0 });
    expect(parseReminder('فكرني الدوا الساعة 12 ونص الضهر')).toMatchObject({ hour: 12, minute: 30 });
    expect(parseReminder('فكرني الدوا الساعة 12 الا ربع الضهر')).toMatchObject({ hour: 11, minute: 45 });
    expect(parseReminder('فكرني الدوا الساعة 12 الا ربع بالليل')).toMatchObject({ hour: 23, minute: 45 });
    expect(parseReminder('فكرني الدوا الساعة 0')).toBeNull();
    expect(parseReminder('فكرني الدوا الساعة 0 الصبح')).toBeNull();
  });

  it('Arabic digits match Western digits', () => {
    expect(parseReminder('فكرني الدوا الساعة ١٠ وربع بالليل')).toEqual(
      parseReminder('فكرني الدوا الساعة 10 وربع بالليل'),
    );
    expect(parseReminder('فكرني الدوا الساعة ٢٣')).toMatchObject({ hour: 23, repeat: 'once' });
  });

  it('24-hour time is accepted only without morning/evening', () => {
    expect(parseReminder('فكرني الدوا الساعة 21')?.hour).toBe(21);
    expect(parseReminder('فكرني الدوا الساعة 21 بالليل')).toBeNull();
  });

  it('normalizes hamza, ta marbuta and diacritics', () => {
    const r = parseReminder('ذكّرني أخذ الدواء السّاعة ثمانية مساءً يومياً');
    expect(r).toEqual({ name: 'اخد الدواء', hour: 20, minute: 0, repeat: 'daily' });
  });

  it('rejects unsupported repeats, specific days and bad names', () => {
    expect(parseReminder('فكرني الدوا الساعة 9 بالليل كل اسبوع')).toBeNull();
    expect(parseReminder('فكرني الدوا الساعة 9 بالليل يوم الجمعة')).toBeNull();
    expect(parseReminder('فكرني الساعة 9 بالليل')).toBeNull();
    expect(parseReminder('فكرني الدوا الساعة 9 الصبح بالليل')).toBeNull();
    expect(parseReminder('فكرني الدوا الساعة عشرين بالليل')).toBeNull();
    expect(parseReminder('')).toBeNull();
    expect(parseReminder('   ')).toBeNull();
  });
});

describe('what Chrome speech recognition writes', () => {
  it.each([
    ['فكرني آخد الدواء الساعة التاسعة مساءً كل يوم', 21, 0, 'daily'],
    ['فكرني اخد الدوا الساعه 9 م كل يوم.', 21, 0, 'daily'],
    ['فكرني آخد الدوا الساعة 9:30 مساء', 21, 30, 'once'],
    ['فكريني اكلم ماما الساعة 8 الصبح', 8, 0, 'once'],
    ['يا عين فكرني اخد العلاج الساعه ٩ بليل كل يوم', 21, 0, 'daily'],
  ])('%s', (text, hour, minute, repeat) => {
    expect(parseReminder(text)).toMatchObject({ hour, minute, repeat });
  });

  it('still refuses a time without morning or evening', () => {
    expect(parseReminder('فكرني اخد الدوا الساعه 9')).toBeNull();
  });
});
