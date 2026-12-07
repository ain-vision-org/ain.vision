// وسيط Gemini على Vercel (W02). المفتاح في متغيّر GEMINI_API_KEY على Vercel بس، عمره ما بيوصل للمتصفح.
// مفيش أي سجل للصورة أو للنص (CLAUDE.md: ممنوع محتوى في السجل الفني)، ومفيش حفظ لأي صورة.
import { apiKeys, withKeys } from './_keys.js';
import { prompts } from './prompts.js';

/** نفس server/settings.toml [gemini] understand (اختبار بيتأكد). GEMINI_MODEL على Vercel بيغيّره من غير كود. */
export const DEFAULT_MODEL = 'gemini-3.5-flash-lite';
export const TIMEOUT_MS = 20000;
export const MAX_IMAGE_CHARS = 3_000_000;

type Task = 'read' | 'scene' | 'money' | 'command';

export const INTENTS = ['read', 'describe', 'count', 'end_count', 'repeat', 'time', 'today', 'reminder', 'delete_reminder', 'yes', 'no', 'faster', 'slower', 'help', 'close', 'see', 'where', 'question', 'unknown'] as const;
export type Intent = (typeof INTENTS)[number];

export interface CommandResult {
  transcript: string;
  intent: Intent;
  reminder: { name: string; hour: number | null; minute: number; daily: boolean } | null;
  answer: string | null;
}

/** رد Gemini على الصوت ← نتيجة مضمونة الشكل. أي حاجة غريبة = unknown. */
export function parseCommand(text: string): CommandResult {
  const empty: CommandResult = { transcript: '', intent: 'unknown', reminder: null, answer: null };
  const m = text.match(/\{[\s\S]*\}/);
  if (!m) return empty;
  let raw: Record<string, unknown>;
  try {
    raw = JSON.parse(m[0]);
  } catch {
    return empty;
  }
  const transcript = typeof raw.transcript === 'string' ? raw.transcript.slice(0, 300) : '';
  const intent = (INTENTS as readonly string[]).includes(raw.intent as string) ? (raw.intent as Intent) : 'unknown';
  let reminder: CommandResult['reminder'] = null;
  const r = raw.reminder as Record<string, unknown> | null | undefined;
  if (r && typeof r === 'object' && typeof r.name === 'string' && r.name.trim()) {
    const hour = typeof r.hour === 'number' && Number.isInteger(r.hour) && r.hour >= 0 && r.hour <= 23 ? r.hour : null;
    const minute = typeof r.minute === 'number' && Number.isInteger(r.minute) && r.minute >= 0 && r.minute <= 59 ? r.minute : 0;
    reminder = { name: r.name.trim().slice(0, 80), hour, minute, daily: r.daily === true };
  }
  const answer = typeof raw.answer === 'string' && raw.answer.trim() ? raw.answer.trim().slice(0, 600) : null;
  return { transcript, intent, reminder, answer };
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
}

export function parseMoney(text: string): number | null {
  const m = text.match(/"value"\s*:\s*(\d+|null)/);
  if (!m || m[1] === 'null') return null;
  const v = Number(m[1]);
  return [5, 10, 20, 50, 100, 200].includes(v) ? v : null;
}

/**
 * «اتكلم» مساعد فاهم: بنبعت آخر كام جملة في المحادثة ووقت دلوقتي ومواعيد النهارده،
 * عشان يكمّل الكلام ويفهم «طب وبكره؟». المحادثة دي في ذاكرة الصفحة بس، مش متخزنة في أي حتة.
 */
export function commandPrompt(history: unknown, context: unknown): string {
  const turns = Array.isArray(history)
    ? history
        .slice(-6)
        .filter((h): h is { user: string; assistant: string } => !!h && typeof (h as { user?: unknown }).user === 'string')
        .map((h) => `المستخدم: ${String(h.user).slice(0, 300)}\nعين: ${String(h.assistant ?? '').slice(0, 300)}`)
    : [];
  const c = (context && typeof context === 'object' ? context : {}) as { now?: unknown; reminders?: unknown };
  const lines: string[] = [prompts.command];
  if (typeof c.now === 'string') lines.push(`الوقت دلوقتي: ${c.now.slice(0, 60)}.`);
  if (Array.isArray(c.reminders) && c.reminders.length)
    lines.push(`مواعيده النهارده: ${c.reminders.slice(0, 20).map((r) => String(r).slice(0, 80)).join('، ')}.`);
  if (turns.length) lines.push(`ده آخر كلام بينكم، كمّل عليه:\n${turns.join('\n')}`);
  return lines.join('\n');
}

export async function handle(req: Request, env: Record<string, string | undefined>, fetcher: typeof fetch = fetch): Promise<Response> {
  if (req.method !== 'POST') return json({ error: 'method' }, 405);
  // الطلب لازم يكون من صفحتنا (عشان محدش تاني يخلّص حصة Gemini المجانية).
  const origin = req.headers.get('origin');
  const host = req.headers.get('x-forwarded-host') ?? req.headers.get('host');
  if (!origin || !host || new URL(origin).host !== host) return json({ error: 'forbidden' }, 403);
  const keys = apiKeys(env);
  if (!keys.length) return json({ error: 'not_configured' }, 503);

  let body: { task?: string; image?: string; audio?: string; history?: unknown; context?: unknown };
  try {
    body = await req.json();
  } catch {
    return json({ error: 'bad_request' }, 400);
  }
  const task = body.task as Task;
  if (!['read', 'scene', 'money', 'command'].includes(task)) return json({ error: 'bad_request' }, 400);
  const media = task === 'command' ? body.audio : body.image;
  if (typeof media !== 'string' || media.length < 100) return json({ error: 'bad_request' }, 400);
  if (media.length > MAX_IMAGE_CHARS) return json({ error: 'too_large' }, 413);
  const mime = task === 'command' ? 'audio/wav' : 'image/jpeg';

  const model = env.GEMINI_MODEL || DEFAULT_MODEL;
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);
  try {
    const r = await withKeys(keys, (key) => fetcher(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
      method: 'POST',
      signal: controller.signal,
      headers: { 'content-type': 'application/json', 'x-goog-api-key': key },
      body: JSON.stringify({
        contents: [{ parts: [{ text: task === 'command' ? commandPrompt(body.history, body.context) : prompts[task] }, { inline_data: { mime_type: mime, data: media } }] }],
        generationConfig: { temperature: 0.1, maxOutputTokens: task === 'money' ? 30 : 800, ...(task === 'command' ? { responseMimeType: 'application/json' } : {}) },
      }),
    }));
    if (r.status === 429) return json({ error: 'busy' }, 429);
    if (!r.ok) return json({ error: 'upstream', status: r.status }, 502);
    const data = (await r.json()) as { candidates?: { content?: { parts?: { text?: string }[] } }[] };
    const text = (data.candidates?.[0]?.content?.parts ?? []).map((p) => p.text ?? '').join('').trim();
    if (task === 'money') return json({ value: parseMoney(text) });
    if (task === 'command') return json(parseCommand(text));
    if (!text || text === 'EMPTY') return json({ text: '' });
    return json({ text });
  } catch {
    return json({ error: controller.signal.aborted ? 'timeout' : 'upstream' }, 504);
  } finally {
    clearTimeout(timer);
  }
}

export function POST(req: Request): Promise<Response> {
  return handle(req, process.env);
}
