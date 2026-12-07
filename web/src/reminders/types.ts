// العقد بين أجزاء الويب أب وجزء التذكيرات (W03).
// الشاشات (W02) بتستخدم الأنواع والدوال دي بس. ماتغيّرش شكلها من غير اتفاق.

export type ReminderRepeat = 'once' | 'daily';

export interface Reminder {
  id: number;
  name: string;
  hour: number; // 0..23
  minute: number; // 0..59
  repeat: ReminderRepeat;
  enabled: boolean;
  /** «مرة واحدة»: الميعاد بالظبط بالـ ISO، عشان مايرنّش تاني بكرة. */
  onceAt?: string;
}

/** نتيجة فهم جملة «فكّرني…». null لو الجملة مش واضحة: عمره ما يخمّن. */
export interface ParsedReminder {
  name: string;
  hour: number;
  minute: number;
  repeat: ReminderRepeat;
}

export type VoiceCommandKind = 'today' | 'time' | 'help' | 'repeat' | 'faster' | 'slower' | 'delete' | 'edit';

export interface VoiceCommand {
  kind: VoiceCommandKind;
  argument?: string;
}

/** التخزين على الموبايل بس (localStorage). الاختبارات بتدّي نسخة في الذاكرة. */
export interface KeyValueStorage {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
}

/**
 * اللي جزء التذكيرات لازم يطلّعه (web/src/reminders/index.ts):
 *
 * parseReminder(text: string): ParsedReminder | null
 * parseVoiceCommand(text: string): VoiceCommand | null
 * nextRing(r: Reminder, now: Date): Date | null
 * todayReminders(all: Reminder[], now: Date): Reminder[]   // مترتبين بالميعاد
 * class ReminderStore { constructor(storage: KeyValueStorage); list(); add(p: ParsedReminder, now: Date); update(r); remove(id); findByName(text) }
 * class ReminderScheduler { constructor(store, onRing: (r: Reminder) => void); start(now?: () => Date); stop() }
 */
export {};
