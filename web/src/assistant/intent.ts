// المستخدم قال إيه وعايز إيه. القواعد بتاعتنا الأول (ثابتة ومن غير نت)، وبعدها رد Gemini لو موجود.
// الكلمات هنا كلمات فهم بس، مش جمل بتتقال للمستخدم.
import type { VoiceCommandResult } from '../ai/gemini';
import { normalizeCommand, parseReminder, parseVoiceCommand } from '../reminders';
import type { ParsedReminder } from '../reminders/types';

export type Action =
  | { kind: 'read' | 'describe' | 'count' | 'end_count' | 'repeat' | 'time' | 'today' | 'faster' | 'slower' | 'help' | 'yes' | 'no' | 'unknown' }
  | { kind: 'reminder'; reminder: ParsedReminder }
  | { kind: 'reminder_needs_period'; name: string }
  | { kind: 'delete'; name: string }
  | { kind: 'close' | 'see' | 'where' }
  | { kind: 'answer'; text: string };

const RULES: [RegExp, Action['kind']][] = [
  [/^(?:اه|ايوه|ايوا|اكيد|تمام|ماشي|نعم|موافق)(?:\s|$)/, 'yes'],
  [/^(?:لا|لاء|لأ|مش عايز|بلاش|الغي)(?:\s|$)/, 'no'],
  [/(?:^|\s)(?:اقرا|اقرأ|اقري|اقراء|اقرالي|اقريلي|ايه المكتوب|مكتوب ايه|المكتوب)(?:\s|$)/, 'read'],
  [/(?:^|\s)(?:اوصف|اوصفلي|وصف|ايه قدامي|ايه اللي قدامي|شايف ايه|قدامي ايه)(?:\s|$)/, 'describe'],
  [/(?:^|\s)(?:خلصت|خلاص العد|كفايه|وقف العد|بس كده)(?:\s|$)/, 'end_count'],
  [/^(?:ارجع|رجوع|اقفل|اقفل الكاميرا|خروج|الرئيسيه)$/, 'close'],
  [/(?:انا فين|فين انا|احنا فين|انا في انهي حته|انا في مكان ايه|مكاني فين|موقعي)/, 'where'],
  [/^(?:افتح الكاميرا|شوف|الكاميرا)$/, 'see'],
  [/(?:معايا كام|عد الفلوس|عدلي|احسب الفلوس|احسبلي)/, 'count'],
];

export function resolveAction(transcript: string, ai: VoiceCommandResult | null = null): Action {
  const text = normalizeCommand(transcript.replace(/[.،,]+/g, ' '));
  if (text) {
    const reminder = parseReminder(transcript);
    if (reminder) return { kind: 'reminder', reminder };
    for (const [re, kind] of RULES) if (re.test(text)) return { kind } as Action;
    const cmd = parseVoiceCommand(text);
    if (cmd) {
      if (cmd.kind === 'delete') return { kind: 'delete', name: cmd.argument ?? '' };
      if (cmd.kind !== 'edit') return { kind: cmd.kind };
    }
  }
  if (!ai) return { kind: 'unknown' };
  switch (ai.intent) {
    case 'reminder': {
      const r = ai.reminder;
      if (!r) return { kind: 'unknown' };
      if (r.hour === null) return { kind: 'reminder_needs_period', name: r.name };
      return { kind: 'reminder', reminder: { name: r.name, hour: r.hour, minute: r.minute, repeat: r.daily ? 'daily' : 'once' } };
    }
    case 'question':
      return ai.answer ? { kind: 'answer', text: ai.answer } : { kind: 'unknown' };
    case 'close':
    case 'see':
    case 'where':
      return { kind: ai.intent };
    case 'delete_reminder':
      return ai.reminder?.name ? { kind: 'delete', name: ai.reminder.name } : { kind: 'unknown' };
    case 'describe':
    case 'read':
    case 'count':
    case 'end_count':
    case 'repeat':
    case 'time':
    case 'today':
    case 'faster':
    case 'slower':
    case 'help':
    case 'yes':
    case 'no':
      return { kind: ai.intent };
    default:
      return { kind: 'unknown' };
  }
}
