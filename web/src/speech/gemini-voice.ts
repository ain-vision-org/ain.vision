// صوت Gemini المصري (W08) مع رجوع لصوت الموبايل لو مفيش نت أو موافقة أو الخدمة مشغولة.
// الجمل اللي بتتكرر (زي «دي خمسين جنيه») بتتخزن على الموبايل، فبتتقال على طول من غير نت بعد أول مرة.
import config from '../config.json';
import type { Synth } from './speaker';

// v3: الأصوات القديمة كان فيها جملة التعليمات (v1) أو التشويش في الآخر (v2)، فبتتمسح.
const CACHE = 'ain-voice-v3';

export function geminiSynth(fallback: Synth, allowed: () => boolean, fetcher: typeof fetch = fetch): Synth {
  const memory = new Map<string, string>(); // نص ← رابط الصوت في الذاكرة
  let audio: HTMLAudioElement | null = null;
  let token = 0;
  let pausedUntil = 0;

  async function cached(text: string): Promise<string | null> {
    const hit = memory.get(text);
    if (hit) return hit;
    try {
      const r = await (await caches.open(CACHE)).match(cacheKey(text));
      if (!r) return null;
      const url = URL.createObjectURL(await r.blob());
      memory.set(text, url);
      return url;
    } catch {
      return null;
    }
  }

  async function fetchVoice(text: string): Promise<string | null> {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), config.tts_timeout_ms);
    try {
      const r = await fetcher('/api/tts', {
        method: 'POST',
        signal: controller.signal,
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ text }),
      });
      if (r.status === 429) pausedUntil = Date.now() + config.tts_busy_pause_ms;
      if (!r.ok) return null;
      const blob = await r.blob();
      try {
        await (await caches.open(CACHE)).put(cacheKey(text), new Response(blob, { headers: { 'content-type': 'audio/wav' } }));
      } catch {
        // التخزين مش متاح (وضع خاص): الصوت بيتقال من غير ما يتحفظ.
      }
      const url = URL.createObjectURL(blob);
      memory.set(text, url);
      return url;
    } catch {
      return null;
    } finally {
      clearTimeout(timer);
    }
  }

  // نمسح الصوت المتخزن من النسخة القديمة.
  if (typeof caches !== 'undefined') for (const old of ['ain-voice-v1', 'ain-voice-v2']) void caches.delete(old).catch(() => undefined);

  return {
    get available() { return true; },
    extraMs: config.tts_timeout_ms,
    cancel() {
      token++;
      audio?.pause();
      audio = null;
      fallback.cancel();
    },
    speak(text, rate, onEnd) {
      const my = ++token;
      void (async () => {
        let url = await cached(text);
        const online = typeof navigator === 'undefined' || navigator.onLine !== false;
        if (!url && allowed() && online && Date.now() > pausedUntil && text.length <= config.tts_max_chars) url = await fetchVoice(text);
        if (my !== token) return; // اتلغت وهي مستنية
        if (!url) return fallback.available ? fallback.speak(text, rate, onEnd) : onEnd();
        const a = new Audio(url);
        a.playbackRate = rate;
        a.onended = onEnd;
        a.onerror = () => (fallback.available ? fallback.speak(text, rate, onEnd) : onEnd());
        audio = a;
        a.play().catch(() => (fallback.available ? fallback.speak(text, rate, onEnd) : onEnd()));
      })();
    },
  };
}

function cacheKey(text: string) {
  return `/__voice/${encodeURIComponent(text)}`;
}
