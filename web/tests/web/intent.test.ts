import { describe, expect, it } from 'vitest';
import { resolveAction } from '../../src/assistant/intent';

describe('what the user wants', () => {
  it.each([
    ['اقرا', 'read'],
    ['اقرأ لي المكتوب', 'read'],
    ['اقريلي الورقة دي', 'read'],
    ['اوصف', 'describe'],
    ['ايه اللي قدامي', 'describe'],
    ['معايا كام', 'count'],
    ['خلصت', 'end_count'],
    ['ايوه', 'yes'],
    ['لا', 'no'],
    ['الساعة كام', 'time'],
    ['عندي ايه النهارده', 'today'],
    ['كرر', 'repeat'],
  ])('%s → %s', (text, kind) => expect(resolveAction(text).kind).toBe(kind));

  it('reminder from our own rules', () => {
    expect(resolveAction('فكرني اخد الدوا الساعة 9 بالليل كل يوم')).toEqual({
      kind: 'reminder',
      reminder: { name: 'اخد الدوا', hour: 21, minute: 0, repeat: 'daily' },
    });
  });

  it('falls back to Gemini when our rules do not understand', () => {
    const a = resolveAction('عايز افتكر الدوا على تسعة بالليل', {
      transcript: 'عايز افتكر الدوا على تسعة بالليل',
      intent: 'reminder',
      reminder: { name: 'الدوا', hour: 21, minute: 0, daily: false },
    });
    expect(a).toEqual({ kind: 'reminder', reminder: { name: 'الدوا', hour: 21, minute: 0, repeat: 'once' } });
  });

  it('asks for morning or evening when the hour is not clear', () => {
    const a = resolveAction('فكرني بالدوا على تسعة', {
      transcript: 'فكرني بالدوا على تسعة', intent: 'reminder', reminder: { name: 'الدوا', hour: null, minute: 0, daily: false },
    });
    expect(a).toEqual({ kind: 'reminder_needs_period', name: 'الدوا' });
  });

  it('unknown stays unknown', () => {
    expect(resolveAction('بطاطس', { transcript: 'بطاطس', intent: 'unknown', reminder: null }).kind).toBe('unknown');
  });
});
