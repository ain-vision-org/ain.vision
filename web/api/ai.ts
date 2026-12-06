// وسيط Gemini على Vercel (W02). المفتاح في متغيّر GEMINI_API_KEY على Vercel بس، عمره ما بيوصل للمتصفح.
// مفيش أي سجل للصورة أو للنص (CLAUDE.md: ممنوع محتوى في السجل الفني)، ومفيش حفظ لأي صورة.
import { prompts } from './prompts.js';

/** نفس server/settings.toml [gemini] understand (اختبار بيتأكد). GEMINI_MODEL على Vercel بيغيّره من غير كود. */
export const DEFAULT_MODEL = 'gemini-3.5-flash-lite';
export const TIMEOUT_MS = 20000;
export const MAX_IMAGE_CHARS = 3_000_000;

type Task = 'read' | 'scene' | 'money';

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
}

export function parseMoney(text: string): number | null {
  const m = text.match(/"value"\s*:\s*(\d+|null)/);
  if (!m || m[1] === 'null') return null;
  const v = Number(m[1]);
  return [5, 10, 20, 50, 100, 200].includes(v) ? v : null;
}

export async function handle(req: Request, env: Record<string, string | undefined>, fetcher: typeof fetch = fetch): Promise<Response> {
  if (req.method !== 'POST') return json({ error: 'method' }, 405);
  // الطلب لازم يكون من صفحتنا (عشان محدش تاني يخلّص حصة Gemini المجانية).
  const origin = req.headers.get('origin');
  const host = req.headers.get('x-forwarded-host') ?? req.headers.get('host');
  if (!origin || !host || new URL(origin).host !== host) return json({ error: 'forbidden' }, 403);
  const key = env.GEMINI_API_KEY;
  if (!key) return json({ error: 'not_configured' }, 503);

  let body: { task?: string; image?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: 'bad_request' }, 400);
  }
  const task = body.task as Task;
  if (!['read', 'scene', 'money'].includes(task)) return json({ error: 'bad_request' }, 400);
  if (typeof body.image !== 'string' || body.image.length < 100) return json({ error: 'bad_request' }, 400);
  if (body.image.length > MAX_IMAGE_CHARS) return json({ error: 'too_large' }, 413);

  const model = env.GEMINI_MODEL || DEFAULT_MODEL;
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);
  try {
    const r = await fetcher(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
      method: 'POST',
      signal: controller.signal,
      headers: { 'content-type': 'application/json', 'x-goog-api-key': key },
      body: JSON.stringify({
        contents: [{ parts: [{ text: prompts[task] }, { inline_data: { mime_type: 'image/jpeg', data: body.image } }] }],
        generationConfig: { temperature: 0.1, maxOutputTokens: task === 'money' ? 30 : 600 },
      }),
    });
    if (r.status === 429) return json({ error: 'busy' }, 429);
    if (!r.ok) return json({ error: 'upstream', status: r.status }, 502);
    const data = (await r.json()) as { candidates?: { content?: { parts?: { text?: string }[] } }[] };
    const text = (data.candidates?.[0]?.content?.parts ?? []).map((p) => p.text ?? '').join('').trim();
    if (task === 'money') return json({ value: parseMoney(text) });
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
