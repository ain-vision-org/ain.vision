import { describe, expect, it } from 'vitest';
import { nextRing, todayReminders, type Reminder } from '../../src/reminders';

const at = (h: number, m = 0, day = 6) => new Date(2026, 11, day, h, m);
const daily = (id: number, hour: number, minute = 0): Reminder => ({
  id, name: `r${id}`, hour, minute, repeat: 'daily', enabled: true,
});

describe('nextRing', () => {
  it('later today, or tomorrow if passed or exactly now', () => {
    expect(nextRing(daily(1, 21), at(20))).toEqual(at(21));
    expect(nextRing(daily(1, 21), at(21))).toEqual(at(21, 0, 7));
    expect(nextRing(daily(1, 8), at(9))).toEqual(at(8, 0, 7));
  });

  it('midnight rolls over the month end', () => {
    expect(nextRing(daily(1, 0), new Date(2026, 11, 31, 23, 59))).toEqual(new Date(2027, 0, 1, 0, 0));
  });

  it('disabled never rings', () => {
    expect(nextRing({ ...daily(1, 21), enabled: false }, at(20))).toBeNull();
  });

  it('once rings at onceAt only while still ahead', () => {
    const once: Reminder = { ...daily(1, 21), repeat: 'once', onceAt: at(21).toISOString() };
    expect(nextRing(once, at(20))).toEqual(at(21));
    expect(nextRing(once, at(21))).toBeNull();
    expect(nextRing(once, at(22))).toBeNull();
  });
});

describe('todayReminders', () => {
  it('sorted by time; includes passed daily; once only on its day; skips disabled', () => {
    const all: Reminder[] = [
      daily(1, 21),
      daily(2, 7, 30),
      { ...daily(3, 12), enabled: false },
      { ...daily(4, 9), repeat: 'once', onceAt: at(9).toISOString() },
      { ...daily(5, 10), repeat: 'once', onceAt: at(10, 0, 7).toISOString() },
      daily(6, 0),
    ];
    expect(todayReminders(all, at(15)).map((r) => r.id)).toEqual([6, 2, 4, 1]);
  });
});
