// بيبص كل 15 ثانية: أي تذكير ميعاده جه من آخر بصّة بيرن مرة واحدة بس.
import { nextRing } from './schedule';
import type { ReminderStore } from './store';
import type { Reminder } from './types';

export const CHECK_INTERVAL_MS = 15_000;

export class ReminderScheduler {
  private timer: ReturnType<typeof setInterval> | null = null;
  private clock: () => Date = () => new Date();
  private lastCheck: Date | null = null;

  constructor(
    private readonly store: ReminderStore,
    private readonly onRing: (r: Reminder) => void,
  ) {}

  /** التذكيرات اللي ميعادها عدّى قبل البداية مابترنّش. */
  start(now: () => Date = () => new Date()): void {
    this.stop();
    this.clock = now;
    this.lastCheck = now();
    this.timer = setInterval(() => this.check(), CHECK_INTERVAL_MS);
  }

  stop(): void {
    if (this.timer !== null) clearInterval(this.timer);
    this.timer = null;
    this.lastCheck = null;
  }

  /** بصّة واحدة (الـ timer بيناديها؛ متاحة للاختبارات). */
  check(): void {
    const now = this.clock();
    const since = this.lastCheck ?? now;
    this.lastCheck = now;
    // الساعة رجعت لورا (تغيير توقيت): مانرنّش حاجة دلوقتي.
    if (now.getTime() <= since.getTime()) return;
    for (const r of this.store.list()) {
      const ring = nextRing(r, since);
      if (ring === null || ring.getTime() > now.getTime()) continue;
      if (r.repeat === 'once') this.store.update({ ...r, enabled: false });
      this.onRing(r);
    }
  }
}
