import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { CHECK_INTERVAL_MS, ReminderScheduler, ReminderStore, type Reminder } from '../../src/reminders';
import { MemoryStorage } from './memory-storage';

describe('ReminderScheduler', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date(2026, 11, 6, 20, 59, 50));
  });
  afterEach(() => vi.useRealTimers());

  const setup = () => {
    const store = new ReminderStore(new MemoryStorage());
    const rung: Reminder[] = [];
    const scheduler = new ReminderScheduler(store, (r) => rung.push(r));
    return { store, rung, scheduler };
  };

  it('rings a daily reminder once, and again the next day', () => {
    const { store, rung, scheduler } = setup();
    store.add({ name: 'الدوا', hour: 21, minute: 0, repeat: 'daily' }, new Date());
    scheduler.start(() => new Date());
    vi.advanceTimersByTime(CHECK_INTERVAL_MS);
    expect(rung.map((r) => r.name)).toEqual(['الدوا']);
    vi.advanceTimersByTime(CHECK_INTERVAL_MS * 10);
    expect(rung).toHaveLength(1);
    expect(store.list()[0].enabled).toBe(true);
    vi.advanceTimersByTime(24 * 60 * 60 * 1000);
    expect(rung).toHaveLength(2);
    scheduler.stop();
  });

  it('once reminder rings once then gets disabled', () => {
    const { store, rung, scheduler } = setup();
    store.add({ name: 'مياه', hour: 21, minute: 0, repeat: 'once' }, new Date());
    scheduler.start();
    vi.advanceTimersByTime(CHECK_INTERVAL_MS);
    expect(rung).toHaveLength(1);
    expect(store.list()[0].enabled).toBe(false);
    vi.advanceTimersByTime(2 * 24 * 60 * 60 * 1000);
    expect(rung).toHaveLength(1);
    scheduler.stop();
  });

  it('does not ring before time, for past reminders, or after stop', () => {
    const { store, rung, scheduler } = setup();
    store.add({ name: 'فات', hour: 20, minute: 0, repeat: 'daily' }, new Date());
    store.add({ name: 'بعدين', hour: 21, minute: 5, repeat: 'daily' }, new Date());
    scheduler.start();
    vi.advanceTimersByTime(CHECK_INTERVAL_MS);
    expect(rung.map((r) => r.name)).toEqual([]);
    scheduler.stop();
    vi.advanceTimersByTime(10 * 60 * 1000);
    expect(rung).toEqual([]);
  });

  it('a clock jump back does not ring again', () => {
    const { store, rung, scheduler } = setup();
    store.add({ name: 'الدوا', hour: 21, minute: 0, repeat: 'daily' }, new Date());
    let now = new Date(2026, 11, 6, 20, 59, 50);
    scheduler.start(() => now);
    now = new Date(2026, 11, 6, 21, 0, 5);
    scheduler.check();
    now = new Date(2026, 11, 6, 20, 59, 0);
    scheduler.check();
    now = new Date(2026, 11, 6, 20, 59, 30);
    scheduler.check();
    expect(rung).toHaveLength(1);
  });
});
