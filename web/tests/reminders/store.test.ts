import { describe, expect, it } from 'vitest';
import { REMINDERS_KEY, ReminderStore } from '../../src/reminders';
import { MemoryStorage } from './memory-storage';

const now = new Date(2026, 11, 6, 20, 0);

describe('ReminderStore', () => {
  it('round-trips through storage as JSON', () => {
    const storage = new MemoryStorage();
    const store = new ReminderStore(storage);
    const a = store.add({ name: ' اخد الدوا ', hour: 21, minute: 0, repeat: 'daily' }, now);
    const b = store.add({ name: 'اشرب مياه', hour: 7, minute: 30, repeat: 'once' }, now);
    expect(a).toEqual({ id: 1, name: 'اخد الدوا', hour: 21, minute: 0, repeat: 'daily', enabled: true });
    expect(b.id).toBe(2);
    expect(new Date(b.onceAt!)).toEqual(new Date(2026, 11, 7, 7, 30));
    expect(JSON.parse(storage.getItem(REMINDERS_KEY)!)).toEqual([a, b]);
    expect(new ReminderStore(storage).list()).toEqual([a, b]);
  });

  it('update, remove, and ids never reuse the max', () => {
    const store = new ReminderStore(new MemoryStorage());
    const a = store.add({ name: 'الدوا', hour: 9, minute: 0, repeat: 'daily' }, now);
    const b = store.add({ name: 'الضغط', hour: 10, minute: 0, repeat: 'daily' }, now);
    expect(store.update({ ...a, hour: 11 })).toBe(true);
    expect(store.list()[0].hour).toBe(11);
    expect(store.update({ ...a, id: 99 })).toBe(false);
    expect(store.remove(a.id)).toBe(true);
    expect(store.remove(a.id)).toBe(false);
    expect(store.list()).toEqual([b]);
    expect(store.add({ name: 'تالت', hour: 8, minute: 0, repeat: 'daily' }, now).id).toBe(3);
  });

  it('findByName normalizes and ignores disabled', () => {
    const store = new ReminderStore(new MemoryStorage());
    const a = store.add({ name: 'دوا الضغط', hour: 9, minute: 0, repeat: 'daily' }, now);
    store.add({ name: 'دوا السكر', hour: 10, minute: 0, repeat: 'daily' }, now);
    const c = store.add({ name: 'الضغط القديم', hour: 11, minute: 0, repeat: 'daily' }, now);
    store.update({ ...c, enabled: false });
    expect(store.findByName('الضغط')).toEqual([a]);
    expect(store.findByName('دوا')).toHaveLength(2);
    expect(store.findByName('مياه')).toEqual([]);
    expect(store.findByName('  ')).toEqual([]);
  });

  it('corrupt storage starts empty instead of crashing', () => {
    const storage = new MemoryStorage();
    storage.setItem(REMINDERS_KEY, '{not json');
    expect(new ReminderStore(storage).list()).toEqual([]);
    storage.setItem(REMINDERS_KEY, JSON.stringify([{ id: 1 }, 'x', { id: 2, name: 'ok', hour: 9, minute: 0, repeat: 'daily', enabled: true }]));
    expect(new ReminderStore(storage).list().map((r) => r.id)).toEqual([2]);
  });
});
