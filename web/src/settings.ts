// الإعدادات على الموبايل بس (localStorage). السرعات من نفس ملف التطبيق (app/assets/config/speech.json).
import speech from '../../app/assets/config/speech.json';

export type Speed = 'normal' | 'faster' | 'slower';
export type Consent = 'yes' | 'no' | null;

const KEY = 'ain.settings';

interface Stored { speed: Speed; consent: Consent }

export interface Storage { getItem(k: string): string | null; setItem(k: string, v: string): void }

export class Settings {
  private data: Stored;
  constructor(private storage: Storage) {
    let parsed: Partial<Stored> = {};
    try {
      parsed = JSON.parse(storage.getItem(KEY) ?? '{}');
    } catch {
      parsed = {};
    }
    this.data = { speed: parsed.speed ?? 'normal', consent: parsed.consent ?? null };
  }

  get speed() { return this.data.speed; }
  set speed(v: Speed) { this.data.speed = v; this.save(); }
  get consent() { return this.data.consent; }
  set consent(v: Consent) { this.data.consent = v; this.save(); }

  /** سرعة المتصفح: 1 = العادي. flutter_tts بيعتبر 0.5 هو العادي، فبنضرب في 2. */
  get rate(): number { return speech.rates[this.data.speed] * 2; }

  faster() { this.speed = this.speed === 'slower' ? 'normal' : 'faster'; }
  slower() { this.speed = this.speed === 'faster' ? 'normal' : 'slower'; }

  private save() {
    try {
      this.storage.setItem(KEY, JSON.stringify(this.data));
    } catch {
      // التخزين مقفول (وضع خاص): الإعدادات بتفضل للجلسة دي بس.
    }
  }
}

export function browserStorage(): Storage {
  try {
    const k = '__ain_test';
    localStorage.setItem(k, '1');
    localStorage.removeItem(k);
    return localStorage;
  } catch {
    const mem = new Map<string, string>();
    return { getItem: (k) => mem.get(k) ?? null, setItem: (k, v) => void mem.set(k, v) };
  }
}
