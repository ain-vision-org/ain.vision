// نقل app/lib/reminders/reminder.dart (nextRing/nextAt) و todayReminders. التوقيت المحلي للجهاز.
import type { Reminder } from './types';

/** أول ميعاد جاي. لو ميعاد النهارده عدّى (أو هو دلوقتي بالظبط): بكرة. */
export function nextAt(r: Pick<Reminder, 'hour' | 'minute'>, now: Date): Date {
  let at = new Date(now.getFullYear(), now.getMonth(), now.getDate(), r.hour, r.minute);
  if (at.getTime() <= now.getTime()) {
    at = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, r.hour, r.minute);
  }
  return at;
}

function onceDate(r: Reminder): Date | null {
  if (r.onceAt === undefined) return null;
  const d = new Date(r.onceAt);
  return Number.isNaN(d.getTime()) ? null : d;
}

/** الرنّة الجاية، أو null لو مقفول، أو «مرة واحدة» وميعاده عدّى. */
export function nextRing(r: Reminder, now: Date): Date | null {
  if (!r.enabled) return null;
  const once = onceDate(r);
  if (r.repeat === 'once' && once !== null) return once.getTime() > now.getTime() ? once : null;
  return nextAt(r, now);
}

function sameDay(a: Date, b: Date): boolean {
  return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
}

/** ميعاد التذكير النهارده، أو null لو مالوش ميعاد النهارده. */
export function todayAt(r: Reminder, now: Date): Date | null {
  if (!r.enabled) return null;
  if (r.repeat === 'once') {
    const once = onceDate(r);
    return once !== null && sameDay(once, now) ? once : null;
  }
  return new Date(now.getFullYear(), now.getMonth(), now.getDate(), r.hour, r.minute);
}

/** تذكيرات النهارده (اللي عدّت واللي جاية)، مترتبين بالميعاد. */
export function todayReminders(all: Reminder[], now: Date): Reminder[] {
  const items: Array<{ r: Reminder; at: number }> = [];
  for (const r of all) {
    const at = todayAt(r, now);
    if (at !== null) items.push({ r, at: at.getTime() });
  }
  items.sort((a, b) => a.at - b.at);
  return items.map((i) => i.r);
}
