// محوّل مؤقت للتذكيرات لحد ما جزء W03 (web/src/reminders/، Claude Code على جهاز صاحب المشروع) يندمج.
// بعد الدمج: الملف ده بيبقى سطر واحد بيعيد تصدير '../reminders'. نفس العقد في reminders/types.ts.
import type { KeyValueStorage, ParsedReminder, Reminder, VoiceCommand } from '../reminders/types';

const KEY = 'ain.reminders';

function normalize(s: string): string {
  return s
    .replace(/[٠-٩]/g, (d) => String('٠١٢٣٤٥٦٧٨٩'.indexOf(d)))
    .replace(/[ً-ٰٟ]/g, '')
    .replace(/[أإآ]/g, 'ا')
    .replace(/ى/g, 'ي')
    .replace(/ة/g, 'ه')
    .replace(/،/g, ' ')
    .replace(/[؟?!.]+\s*$/, '')
    .replace(/\s+/g, ' ')
    .trim();
}

const hourWords: Record<string, number> = {
  واحد: 1, واحده: 1, اتنين: 2, اثنين: 2, تلاته: 3, ثلاثه: 3, اربعه: 4, خمسه: 5, سته: 6,
  سبعه: 7, تمانيه: 8, ثمانيه: 8, تسعه: 9, عشره: 10, حداشر: 11, احداشر: 11, اتناشر: 12, اثناشر: 12,
};

export function parseReminder(input: string): ParsedReminder | null {
  const text = normalize(input);
  if (/(?:^|\s)(بكره|بكرا|الاسبوع|الجمعه|السبت|الاحد|الاتنين|الثلاثاء|الاربعاء|الخميس)(?:\s|$)/.test(text)) return null;
  const cmd = text.match(/^(?:فكرني|ذكرني|نبهني|عايزك تفكرني)\s+(.+)$/);
  if (!cmd) return null;
  const body = cmd[1];
  const time = body.match(/(?:الساعه|ساعه)\s+(\d{1,2}|[ء-ي]+)(?:\s+(ونص|وربع|الا\s+ربع))?/);
  if (!time || time.index === undefined) return null;
  let hour = /^\d+$/.test(time[1]) ? Number(time[1]) : hourWords[time[1]];
  if (hour === undefined || hour > 23 || hour < 0) return null;
  const after = body.slice(time.index + time[0].length);
  const morning = /(?:الصبح|صباحا|الفجر)/.test(after);
  const night = /(?:بالليل|الليل)/.test(after);
  const evening = /(?:بالليل|الليل|المسا|مساء|بالضهر|الضهر|العصر)/.test(after);
  if (morning === evening && hour <= 12) return null;
  if (hour > 12 && (morning || evening)) return null;
  if (hour === 0 && (morning || evening)) return null;
  if (hour <= 12) {
    if ((night && (hour === 12 || hour <= 4)) || (morning && hour === 12)) hour = hour === 12 ? 0 : hour;
    else if (evening && hour < 12) hour += 12;
  }
  let minute = 0;
  if (time[2] === 'ونص') minute = 30;
  if (time[2] === 'وربع') minute = 15;
  if (time[2]?.startsWith('الا')) {
    minute = 45;
    hour = (hour + 23) % 24;
  }
  const name = body.slice(0, time.index).trim().replace(/^(اخد|اخذ)\s+/, 'اخد ');
  if (name.length < 2 || name.length > 80) return null;
  if (/(?:كل\s+اسبوع|كل\s+شهر|كل\s+ساعه)/.test(after)) return null;
  const repeat = /(?:كل\s+يوم|يوميا|يومي)/.test(after) ? 'daily' : 'once';
  return { name, hour, minute, repeat };
}

export function parseVoiceCommand(input: string): VoiceCommand | null {
  const n = normalize(input.toLowerCase());
  if (!n) return null;
  if (/^(?:الساعه كام|الساعه كام دلوقتي|دلوقتي الساعه كام|الوقت كام)$/.test(n)) return { kind: 'time' };
  if (/^(?:ساعدني|عين بتعمل ايه|بتعمل ايه|اقدر اقول ايه|الاوامر)$/.test(n)) return { kind: 'help' };
  if (/^(?:عندي ايه النهارده|مواعيدي النهارده|تذكيراتي النهارده|قول مواعيدي|قول تذكيراتي|عندي مواعيد ايه اليوم)$/.test(n)) return { kind: 'today' };
  if (/^(?:كرر|عيد|قول تاني|كرر اخر رد|عيد اللي قلته|عيد تاني)$/.test(n)) return { kind: 'repeat' };
  if (/^(?:ابطا|اتكلم ابطا|بالراحه|اتكلم بالراحه|بطا الصوت)$/.test(n)) return { kind: 'slower' };
  if (/^(?:اسرع|اتكلم اسرع|زود سرعه الكلام)$/.test(n)) return { kind: 'faster' };
  const del = n.match(/^(?:امسح|احذف|شيل)\s+(?:تذكير|ميعاد)\s+(.+)$/);
  if (del) return { kind: 'delete', argument: del[1].trim() };
  const edit = n.match(/^(?:غير|عدل|تعديل)\s+(?:ميعاد|موعد|تذكير)\s+(.+)$/);
  if (edit) return { kind: 'edit', argument: edit[1].trim() };
  return null;
}

export function nextRing(r: Reminder, now: Date): Date | null {
  if (!r.enabled) return null;
  if (r.repeat === 'once' && r.onceAt) {
    const at = new Date(r.onceAt);
    return at > now ? at : null;
  }
  const at = new Date(now.getFullYear(), now.getMonth(), now.getDate(), r.hour, r.minute);
  if (at <= now) at.setDate(at.getDate() + 1);
  return at;
}

export function todayReminders(all: Reminder[], now: Date): Reminder[] {
  return all
    .filter((r) => r.enabled && (r.repeat === 'daily' || (r.onceAt && new Date(r.onceAt).toDateString() === now.toDateString())))
    .sort((a, b) => a.hour * 60 + a.minute - (b.hour * 60 + b.minute));
}

export class ReminderStore {
  constructor(private storage: KeyValueStorage) {}

  list(): Reminder[] {
    try {
      return JSON.parse(this.storage.getItem(KEY) ?? '[]') as Reminder[];
    } catch {
      return [];
    }
  }

  add(p: ParsedReminder, now: Date): Reminder {
    const all = this.list();
    const id = all.reduce((m, r) => Math.max(m, r.id), 0) + 1;
    const r: Reminder = { id, ...p, enabled: true };
    if (p.repeat === 'once') {
      const at = new Date(now.getFullYear(), now.getMonth(), now.getDate(), p.hour, p.minute);
      if (at <= now) at.setDate(at.getDate() + 1);
      r.onceAt = at.toISOString();
    }
    this.save([...all, r]);
    return r;
  }

  update(r: Reminder) { this.save(this.list().map((x) => (x.id === r.id ? r : x))); }
  remove(id: number) { this.save(this.list().filter((x) => x.id !== id)); }

  findByName(text: string): Reminder | null {
    const q = normalize(text);
    return this.list().find((r) => normalize(r.name).includes(q) || q.includes(normalize(r.name))) ?? null;
  }

  private save(all: Reminder[]) { this.storage.setItem(KEY, JSON.stringify(all)); }
}

export class ReminderScheduler {
  private timer: ReturnType<typeof setInterval> | null = null;
  private rung = new Set<string>();
  constructor(private store: ReminderStore, private onRing: (r: Reminder) => void) {}

  start(now: () => Date = () => new Date()) {
    this.stop();
    const tick = () => {
      const t = now();
      for (const r of this.store.list()) {
        if (!r.enabled) continue;
        const due = r.repeat === 'once' && r.onceAt ? new Date(r.onceAt) : new Date(t.getFullYear(), t.getMonth(), t.getDate(), r.hour, r.minute);
        const key = `${r.id}@${due.toISOString()}`;
        if (due <= t && t.getTime() - due.getTime() < 5 * 60_000 && !this.rung.has(key)) {
          this.rung.add(key);
          if (r.repeat === 'once') this.store.update({ ...r, enabled: false });
          this.onRing(r);
        }
      }
    };
    tick();
    this.timer = setInterval(tick, 15_000);
  }

  stop() {
    if (this.timer) clearInterval(this.timer);
    this.timer = null;
  }
}
