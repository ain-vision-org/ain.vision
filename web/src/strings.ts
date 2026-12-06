// كل الجمل اللي بتتقال للمستخدم. المصدر الأساسي ملف الجمل بتاع التطبيق (app_ar.arb)،
// والجمل اللي خاصة بالويب بس في web/src/strings.web.json. مفيش جملة جوه الكود.
import arbRaw from '../../app/lib/l10n/app_ar.arb?raw';
import web from './strings.web.json';

const arb = JSON.parse(arbRaw) as Record<string, unknown>;

const table: Record<string, string> = {};
for (const [k, v] of Object.entries(arb)) {
  if (!k.startsWith('@') && typeof v === 'string') table[k] = v;
}
for (const [k, v] of Object.entries(web)) {
  if (!k.startsWith('_') && typeof v === 'string') table[k] = v;
}

export type Params = Record<string, string | number>;

/** الجملة بالاسم، والـ {x} بتتملي من [params]. اسم مش موجود = غلطة في الكود. */
export function t(key: string, params: Params = {}): string {
  const raw = table[key];
  if (raw === undefined) throw new Error(`missing string: ${key}`);
  return raw.replace(/\{(\w+)\}/g, (_, name: string) => (name in params ? String(params[name]) : `{${name}}`));
}

export function hasString(key: string): boolean {
  return key in table;
}
