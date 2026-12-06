// نقل app/lib/reminders/egyptian_reminder_parser.dart و voice_command_parser.dart.
// الكلمات هنا كلمات فهم بس (tokens)، مش جمل بتتقال للمستخدم. أي جملة مش واضحة: null، من غير تخمين.
import type { ParsedReminder, VoiceCommand } from './types';

const ARABIC_DIGITS = '٠١٢٣٤٥٦٧٨٩';

const HOUR_WORDS: Record<string, number> = {
  'واحد': 1, 'واحده': 1, 'اولى': 1,
  'اتنين': 2, 'اثنين': 2, 'تنين': 2,
  'تلاته': 3, 'ثلاثه': 3, 'اربعه': 4,
  'خمسه': 5, 'سته': 6, 'سبعه': 7,
  'تمانيه': 8, 'ثمانيه': 8, 'تسعه': 9,
  'عشره': 10, 'حداشر': 11, 'احداشر': 11,
  'اتناشر': 12, 'اثناشر': 12,
  // الصيغ اللي محرّك الكلام بيكتبها كتير («الساعة التاسعة»).
  'الواحده': 1, 'التانيه': 2, 'الثانيه': 2, 'التالته': 3, 'الثالثه': 3, 'الرابعه': 4,
  'الخامسه': 5, 'السادسه': 6, 'السابعه': 7, 'التامنه': 8, 'الثامنه': 8, 'التاسعه': 9,
  'العاشره': 10, 'الحداشر': 11, 'الاتناشر': 12,
};

/** الأرقام العربية (٠-٩) لأرقام عادية. */
export function toWesternDigits(source: string): string {
  return source.replace(/[٠-٩]/g, (d) => String(ARABIC_DIGITS.indexOf(d)));
}

/** التشكيل والهمزات والتاء المربوطة: نفس توحيد نسخة الموبايل. */
function unifyLetters(source: string): string {
  return source
    .replace(/[ً-ٰٟ]/g, '')
    .replace(/أ/g, 'ا')
    .replace(/إ/g, 'ا')
    .replace(/آ/g, 'ا')
    .replace(/ى/g, 'ي')
    .replace(/ة/g, 'ه')
    .replace(/،/g, ' ');
}

const DAY_WORDS = /(?:^|\s)(بكره|بكرا|بعد بكره|الاسبوع|الجمعه|السبت|الاحد|الاتنين|الثلاثاء|الاربعاء|الخميس)(?:\s|$)/;
const COMMAND = /^(?:يا عين\s+)?(?:فكرني|فكريني|ذكرني|ذكريني|نبهني|نبهيني|عايزك تفكرني)\s+(.+)$/;
const TIME = /(?:الساعه|ساعه)\s+(\d{1,2}|[ء-ي]+)(?::(\d{2}))?(?:\s+(ونص|وربع|الا\s+ربع))?/;

/** «فكّرني…»: الصبح/بالليل لازم تتقال للساعات 1-12. */
export function parseReminder(input: string): ParsedReminder | null {
  const text = unifyLetters(toWesternDigits(input)).replace(/[.؟?!]+/g, ' ').replace(/\s+/g, ' ').trim();
  if (text.length === 0) return null;
  // تذكير ليوم معيّن محتاج تقويم: مش مدعوم.
  if (DAY_WORDS.test(text)) return null;
  const command = COMMAND.exec(text);
  if (command === null) return null;
  const body = command[1];
  const time = TIME.exec(body);
  if (time === null) return null;
  const token = time[1];
  let hour: number | undefined = /^\d+$/.test(token) ? Number(token) : HOUR_WORDS[token];
  if (hour === undefined || hour > 23 || hour < 0) return null;

  const timeEnd = time.index + time[0].length;
  const after = body.substring(timeEnd);
  // «ص» و«م» لوحدهم: محرّك الكلام بيكتب «9 م» أو «9:00 ص».
  const morning = /(?:الصبح|صباحا|صباح|الفجر|(?:^|\s)ص(?:\s|$))/.test(after);
  const night = /(?:بالليل|الليل|بليل)/.test(after);
  const evening = /(?:بالليل|الليل|بليل|المسا|مساء|بالضهر|الضهر|العصر|(?:^|\s)م(?:\s|$))/.test(after);
  if (morning === evening && hour <= 12) return null;
  if (hour > 12 && (morning || evening)) return null;
  if (hour === 0 && (morning || evening)) return null;
  if (hour <= 12) {
    if ((night && (hour === 12 || hour <= 4)) || (morning && hour === 12)) {
      hour = hour === 12 ? 0 : hour;
    } else if (evening && hour < 12) {
      hour += 12;
    }
  }
  let minute = time[2] !== undefined ? Number(time[2]) : 0;
  if (minute > 59) return null;
  const fraction = time[3];
  if (fraction === 'ونص') minute = 30;
  if (fraction === 'وربع') minute = 15;
  if (fraction !== undefined && fraction.includes('ربع') && fraction.startsWith('الا')) {
    minute = 45;
    hour = (hour + 23) % 24;
  }
  const name = body.substring(0, time.index).trim().replace(/^(اخد|اخذ)\s+/, 'اخد ');
  if (name.length < 2 || name.length > 80) return null;
  if (/(?:كل\s+اسبوع|كل\s+شهر|كل\s+ساعه)/.test(after)) return null;
  const repeat = /(?:كل\s+يوم|يوميا|يومي)/.test(after) ? 'daily' : 'once';
  return { name, hour, minute, repeat };
}

/** توحيد كلام الأوامر (ونفس التوحيد بيتستخدم في البحث بالاسم). */
export function normalizeCommand(source: string): string {
  return unifyLetters(source.toLowerCase())
    .replace(/[؟?!]+\s*$/, '')
    .replace(/\s+/g, ' ')
    .trim();
}

const SIMPLE_COMMANDS: ReadonlyArray<[RegExp, VoiceCommand['kind']]> = [
  [/^(?:الساعه كام|الساعه كام دلوقتي|دلوقتي الساعه كام|الوقت كام)$/, 'time'],
  [/^(?:ساعدني|عين بتعمل ايه|بتعمل ايه|اقدر اقول ايه|الاوامر)$/, 'help'],
  [/^(?:عندي ايه النهارده|مواعيدي النهارده|تذكيراتي النهارده|قول مواعيدي|قول تذكيراتي|عندي مواعيد ايه اليوم)$/, 'today'],
  [/^(?:كرر|عيد|قول تاني|كرر اخر رد|عيد اللي قلته|عيد تاني)$/, 'repeat'],
  [/^(?:ابطا|اتكلم ابطا|بالراحه|اتكلم بالراحه|بطا الصوت)$/, 'slower'],
  [/^(?:اسرع|اتكلم اسرع|زود سرعه الكلام)$/, 'faster'],
];

const DELETE = /^(?:امسح|احذف|شيل)\s+(?:تذكير|ميعاد)\s+(.+)$/;
const EDIT = /^(?:غير|عدل|تعديل)\s+(?:ميعاد|موعد|تذكير)\s+(.+)$/;

/** أوامر ثابتة. أي حاجة مش معروفة: null، عشان مايتمسحش حاجة بالغلط. */
export function parseVoiceCommand(input: string): VoiceCommand | null {
  const normalized = normalizeCommand(input);
  if (normalized.length === 0) return null;
  for (const [pattern, kind] of SIMPLE_COMMANDS) {
    if (pattern.test(normalized)) return { kind };
  }
  const del = DELETE.exec(normalized)?.[1].trim();
  if (del) return { kind: 'delete', argument: del };
  const edit = EDIT.exec(normalized)?.[1].trim();
  if (edit) return { kind: 'edit', argument: edit };
  return null;
}
