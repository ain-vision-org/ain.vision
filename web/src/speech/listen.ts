import config from '../config.json';

// المايك بيفتح بعد ضغطة بس (قرار 26). محرّك المتصفح (كروم بيبعت الصوت لخدمة جوجل)، والكتابة احتياطي دايمًا.
type Rec = {
  lang: string;
  interimResults: boolean;
  maxAlternatives: number;
  onresult: ((e: { results: ArrayLike<ArrayLike<{ transcript: string }>> }) => void) | null;
  onerror: ((e: { error: string }) => void) | null;
  onend: (() => void) | null;
  start(): void;
  abort(): void;
};

function ctor(): (new () => Rec) | null {
  const w = globalThis as unknown as { SpeechRecognition?: new () => Rec; webkitSpeechRecognition?: new () => Rec };
  return w.SpeechRecognition ?? w.webkitSpeechRecognition ?? null;
}

export const micSupported = () => ctor() !== null;

export type ListenResult = { ok: true; text: string } | { ok: false; reason: 'unsupported' | 'denied' | 'nothing' };

/** [abort] بيقفل المايك على طول (لما المستخدم يخرج من الشاشة). */
export function listenOnce(timeoutMs = config.mic_timeout_ms): { result: Promise<ListenResult>; abort: () => void } {
  const C = ctor();
  if (!C) return { result: Promise.resolve({ ok: false, reason: 'unsupported' }), abort: () => undefined };
  let abort = () => undefined as void;
  const result = new Promise<ListenResult>((resolve) => {
    const r = new C();
    let done = false;
    const finish = (res: ListenResult) => {
      if (done) return;
      done = true;
      clearTimeout(timer);
      try { r.abort(); } catch { /* اتقفل خلاص */ }
      resolve(res);
    };
    const timer = setTimeout(() => finish({ ok: false, reason: 'nothing' }), timeoutMs);
    r.lang = 'ar-EG';
    r.interimResults = false;
    r.maxAlternatives = 1;
    r.onresult = (e) => {
      const text = e.results[0]?.[0]?.transcript?.trim() ?? '';
      finish(text ? { ok: true, text } : { ok: false, reason: 'nothing' });
    };
    r.onerror = (e) =>
      finish({ ok: false, reason: e.error === 'not-allowed' || e.error === 'service-not-allowed' ? 'denied' : 'nothing' });
    r.onend = () => finish({ ok: false, reason: 'nothing' });
    abort = () => finish({ ok: false, reason: 'nothing' });
    try {
      r.start();
    } catch {
      finish({ ok: false, reason: 'nothing' });
    }
  });
  return { result, abort: () => abort() };
}
