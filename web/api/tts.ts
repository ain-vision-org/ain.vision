// صوت Gemini (W08): نص ← كلام بالعامية المصرية. المفتاح في GEMINI_API_KEY على Vercel بس.
// مفيش أي سجل للنص (ممكن يكون اسم دوا). بيرجّع WAV جاهز يتشغّل.
import { apiKeys, withKeys } from './_keys.js';

/** نفس server/settings.toml [gemini] tts (اختبار بيتأكد). GEMINI_TTS_MODEL على Vercel بيغيّره من غير كود. */
export const DEFAULT_TTS_MODEL = 'gemini-3.8-flash-lite-tts';
/** نفس voice/voice_config.json: أول صوت في voices. اللهجة من languageCode بس: أي تعليمات في النص كان بيقراها بصوت عالي. */
export const VOICE = 'Kore';
export const MAX_CHARS = 700;
export const TIMEOUT_MS = 15000;

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
}

/** بيشيل السكوت من أول وآخر الصوت (Gemini ساعات بيزوّد ثواني فاضية). */
export function trimSilence(pcm: Uint8Array, threshold = 400): Uint8Array {
  const v = new DataView(pcm.buffer, pcm.byteOffset, pcm.byteLength);
  const n = Math.floor(pcm.length / 2);
  let a = 0;
  let b = n - 1;
  while (a < n && Math.abs(v.getInt16(a * 2, true)) < threshold) a++;
  while (b > a && Math.abs(v.getInt16(b * 2, true)) < threshold) b--;
  const pad = 2400; // عُشر ثانية قبل وبعد عشان الكلام مايتقطعش
  a = Math.max(0, a - pad);
  b = Math.min(n - 1, b + pad);
  return pcm.subarray(a * 2, (b + 1) * 2);
}

/**
 * Gemini بيزوّد في آخر الصوت «تشويش» عالي زي اللاسلكي بعد سكتة قصيرة.
 * بندوّر على آخر سكتة (150 مللي ثانية أو أكتر)، ولو اللي بعدها أقصر من 600 مللي ثانية بنشيله،
 * وبعدين بنعمل fade صغير في الأول والآخر عشان مايبقاش فيه «تكّة».
 */
export function cleanTail(pcm: Uint8Array, rate = 24000): Uint8Array {
  const n = Math.floor(pcm.length / 2);
  const samples = new Int16Array(n);
  const v = new DataView(pcm.buffer, pcm.byteOffset, pcm.byteLength);
  for (let i = 0; i < n; i++) samples[i] = v.getInt16(i * 2, true);
  const win = Math.round(rate * 0.05);
  const windows = Math.floor(n / win);
  const quiet: boolean[] = [];
  const rms: number[] = [];
  for (let w = 0; w < windows; w++) {
    let sum = 0;
    for (let i = w * win; i < (w + 1) * win; i++) sum += samples[i] * samples[i];
    rms.push(Math.sqrt(sum / win));
    quiet.push(rms[w] < 300);
  }
  let end = n;
  // تشويش عالي في آخر 0.6 ثانية بعد وقفة قصيرة: أعلى من ضعف الكلام العادي، فبنقص من عند الوقفة.
  const loud = rms.filter((r) => r >= 300).sort((a, b) => a - b);
  const median = loud.length ? loud[Math.floor(loud.length / 2)] : 0;
  for (let w = Math.max(1, windows - 12); median && w < windows; w++) {
    if (rms[w] <= 2.2 * median) continue;
    let dip = -1;
    for (let d = w - 1; d >= Math.max(0, w - 3); d--) if (rms[d] < 0.3 * median) { dip = d; break; }
    if (dip >= 0) { end = (dip + 1) * win; break; }
  }
  for (let w = windows - 1, run = 0; w >= 0; w--) {
    if (quiet[w]) {
      run++;
      if (run >= 3) {
        const tail = n - (w + run) * win;
        if (tail > 0 && tail < rate * 0.6) end = Math.min(end, (w + 1) * win);
        break;
      }
    } else run = 0;
  }
  const out = samples.slice(0, end);
  const fade = Math.min(Math.round(rate * 0.01), Math.floor(out.length / 2));
  for (let i = 0; i < fade; i++) {
    out[i] = Math.round((out[i] * i) / fade);
    out[out.length - 1 - i] = Math.round((out[out.length - 1 - i] * i) / fade);
  }
  return new Uint8Array(out.buffer);
}

/** PCM 16-bit mono ← WAV. */
export function pcmToWav(pcm: Uint8Array, rate: number): Uint8Array {
  const out = new Uint8Array(44 + pcm.length);
  const v = new DataView(out.buffer);
  const str = (o: number, s: string) => { for (let i = 0; i < s.length; i++) out[o + i] = s.charCodeAt(i); };
  str(0, 'RIFF');
  v.setUint32(4, 36 + pcm.length, true);
  str(8, 'WAVE');
  str(12, 'fmt ');
  v.setUint32(16, 16, true);
  v.setUint16(20, 1, true);
  v.setUint16(22, 1, true);
  v.setUint32(24, rate, true);
  v.setUint32(28, rate * 2, true);
  v.setUint16(32, 2, true);
  v.setUint16(34, 16, true);
  str(36, 'data');
  v.setUint32(40, pcm.length, true);
  out.set(pcm, 44);
  return out;
}

/** موديل الصوت ساعات بيرجّع رد من غير صوت: بنجرّب مرة كمان قبل ما نرجع لصوت الموبايل. */
export async function handle(req: Request, env: Record<string, string | undefined>, fetcher: typeof fetch = fetch): Promise<Response> {
  const body = await req.text();
  const again = () => new Request(req.url, { method: req.method, headers: req.headers, body: req.method === 'POST' ? body : undefined });
  const first = await once(again(), env, fetcher);
  return first.status === 502 ? once(again(), env, fetcher) : first;
}

async function once(req: Request, env: Record<string, string | undefined>, fetcher: typeof fetch): Promise<Response> {
  if (req.method !== 'POST') return json({ error: 'method' }, 405);
  const origin = req.headers.get('origin');
  const host = req.headers.get('x-forwarded-host') ?? req.headers.get('host');
  if (!origin || !host || new URL(origin).host !== host) return json({ error: 'forbidden' }, 403);
  const keys = apiKeys(env);
  if (!keys.length) return json({ error: 'not_configured' }, 503);
  let text = '';
  try {
    text = String(((await req.json()) as { text?: unknown }).text ?? '').trim();
  } catch {
    return json({ error: 'bad_request' }, 400);
  }
  if (!text || text.length > MAX_CHARS) return json({ error: 'bad_request' }, 400);

  const model = env.GEMINI_TTS_MODEL || DEFAULT_TTS_MODEL;
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);
  try {
    const r = await withKeys(keys, (key) => fetcher(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
      method: 'POST',
      signal: controller.signal,
      headers: { 'content-type': 'application/json', 'x-goog-api-key': key },
      body: JSON.stringify({
        contents: [{ parts: [{ text }] }],
        generationConfig: {
          responseModalities: ['AUDIO'],
          speechConfig: { languageCode: 'ar-EG', voiceConfig: { prebuiltVoiceConfig: { voiceName: VOICE } } },
        },
      }),
    }));
    if (r.status === 429) return json({ error: 'busy' }, 429);
    if (!r.ok) return json({ error: 'upstream', status: r.status }, 502);
    const data = (await r.json()) as { candidates?: { content?: { parts?: { inlineData?: { mimeType?: string; data?: string } }[] } }[] };
    const part = data.candidates?.[0]?.content?.parts?.find((p) => p.inlineData?.data)?.inlineData;
    if (!part?.data) return json({ error: 'empty' }, 502);
    const rate = Number(/rate=(\d+)/.exec(part.mimeType ?? '')?.[1] ?? 24000);
    const wav = pcmToWav(trimSilence(cleanTail(Uint8Array.from(atob(part.data), (c) => c.charCodeAt(0)), rate)), rate);
    return new Response(wav.buffer as ArrayBuffer, { status: 200, headers: { 'content-type': 'audio/wav', 'cache-control': 'no-store' } });
  } catch {
    return json({ error: controller.signal.aborted ? 'timeout' : 'upstream' }, 504);
  } finally {
    clearTimeout(timer);
  }
}

export function POST(req: Request): Promise<Response> {
  return handle(req, process.env);
}
