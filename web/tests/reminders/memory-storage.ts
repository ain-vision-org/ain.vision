import type { KeyValueStorage } from '../../src/reminders';

/** تخزين في الذاكرة للاختبارات بدل localStorage. */
export class MemoryStorage implements KeyValueStorage {
  data = new Map<string, string>();
  getItem(key: string) { return this.data.get(key) ?? null; }
  setItem(key: string, value: string) { this.data.set(key, value); }
}
