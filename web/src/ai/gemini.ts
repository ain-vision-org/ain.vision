// محوّل Gemini في المتصفح (كل خدمة خارجية ورا محوّل). بيكلّم /api/ai بس، ومعاه مهلة.
// أي فشل = نتيجة واضحة، والشاشة بترجع للي شغال جوه الموبايل.

export type AiFailure = 'offline' | 'busy' | 'failed';
export type AiResult<T> = { ok: true; value: T } | { ok: false; reason: AiFailure };

import config from '../config.json';

export const AI_TIMEOUT_MS = config.ai_timeout_ms;

export async function askAi<T extends 'read' | 'scene' | 'money'>(
  task: T,
  imageBase64: string,
  fetcher: typeof fetch = fetch,
): Promise<AiResult<T extends 'money' ? number | null : string>> {
  if (typeof navigator !== 'undefined' && navigator.onLine === false) return { ok: false, reason: 'offline' };
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), AI_TIMEOUT_MS);
  try {
    const r = await fetcher('/api/ai', {
      method: 'POST',
      signal: controller.signal,
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ task, image: imageBase64 }),
    });
    if (r.status === 429) return { ok: false, reason: 'busy' };
    if (!r.ok) return { ok: false, reason: 'failed' };
    const data = (await r.json()) as { text?: string; value?: number | null };
    const value = task === 'money' ? (data.value ?? null) : (data.text ?? '');
    return { ok: true, value: value as never };
  } catch {
    // من غير نت = offline. أي فشل تاني والنت موجود (مهلة، رد بايظ) = failed.
    return { ok: false, reason: typeof navigator !== 'undefined' && navigator.onLine === false ? 'offline' : 'failed' };
  } finally {
    clearTimeout(timer);
  }
}
