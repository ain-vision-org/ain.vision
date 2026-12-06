// التذكيرات على الجهاز بس، JSON في مفتاح واحد. ملف بايظ: نبدأ فاضي بدل ما التطبيق يقع.
import { normalizeCommand } from './parser';
import { nextAt } from './schedule';
import type { KeyValueStorage, ParsedReminder, Reminder } from './types';

export const REMINDERS_KEY = 'ain.reminders';

function isReminder(v: unknown): v is Reminder {
  if (typeof v !== 'object' || v === null) return false;
  const r = v as Record<string, unknown>;
  return (
    Number.isInteger(r.id) &&
    typeof r.name === 'string' &&
    Number.isInteger(r.hour) && (r.hour as number) >= 0 && (r.hour as number) <= 23 &&
    Number.isInteger(r.minute) && (r.minute as number) >= 0 && (r.minute as number) <= 59 &&
    (r.repeat === 'once' || r.repeat === 'daily') &&
    typeof r.enabled === 'boolean' &&
    (r.onceAt === undefined || typeof r.onceAt === 'string')
  );
}

export class ReminderStore {
  constructor(private readonly storage: KeyValueStorage) {}

  /** كل التذكيرات، بالترتيب اللي اتضافت بيه. بتتقري من التخزين كل مرة. */
  list(): Reminder[] {
    const raw = this.storage.getItem(REMINDERS_KEY);
    if (raw === null) return [];
    try {
      const data: unknown = JSON.parse(raw);
      return Array.isArray(data) ? data.filter(isReminder) : [];
    } catch {
      return [];
    }
  }

  /** «مرة واحدة» بتاخد ميعادها بالظبط (أول مرة جاية بعد now). */
  add(p: ParsedReminder, now: Date): Reminder {
    const all = this.list();
    const id = all.reduce((max, r) => (r.id > max ? r.id : max), 0) + 1;
    const reminder: Reminder = {
      id,
      name: p.name.trim(),
      hour: p.hour,
      minute: p.minute,
      repeat: p.repeat,
      enabled: true,
    };
    if (p.repeat === 'once') reminder.onceAt = nextAt(p, now).toISOString();
    this.save([...all, reminder]);
    return reminder;
  }

  /** بيبدّل التذكير اللي ليه نفس الرقم. false لو مش موجود. */
  update(r: Reminder): boolean {
    const all = this.list();
    const index = all.findIndex((x) => x.id === r.id);
    if (index < 0) return false;
    all[index] = { ...r };
    this.save(all);
    return true;
  }

  /** false لو مش موجود. */
  remove(id: number): boolean {
    const all = this.list();
    const rest = all.filter((r) => r.id !== id);
    if (rest.length === all.length) return false;
    this.save(rest);
    return true;
  }

  /** التذكيرات الشغالة اللي اسمها فيه الكلام ده (بعد التوحيد). أكتر من واحد = الشاشة تسأل. */
  findByName(text: string): Reminder[] {
    const search = normalizeCommand(text);
    if (search.length === 0) return [];
    return this.list().filter((r) => r.enabled && normalizeCommand(r.name).includes(search));
  }

  private save(all: Reminder[]): void {
    this.storage.setItem(REMINDERS_KEY, JSON.stringify(all));
  }
}
