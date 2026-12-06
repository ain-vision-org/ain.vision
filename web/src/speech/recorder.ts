// تسجيل جملة واحدة بعد ضغطة (قرار 26). بيقف لوحده لما المستخدم يسكت، وبيطلّع WAV 16kHz mono.
// الصوت في الذاكرة بس، مابيتحفظش.
import config from '../config.json';

export type RecordResult =
  | { ok: true; wavBase64: string }
  | { ok: false; reason: 'denied' | 'unsupported' | 'silence' | 'aborted' };

export interface Recording { result: Promise<RecordResult>; stop: () => void; abort: () => void }

const TARGET_RATE = 16000;

export function recordUtterance(): Recording {
  let stopFn = () => undefined as void;
  let abortFn = () => undefined as void;
  const result = new Promise<RecordResult>((resolve) => {
    if (!navigator.mediaDevices?.getUserMedia || typeof AudioContext === 'undefined') {
      resolve({ ok: false, reason: 'unsupported' });
      return;
    }
    let finished = false;
    navigator.mediaDevices
      .getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, channelCount: 1 } })
      .then((stream) => {
        const ctx = new AudioContext();
        const source = ctx.createMediaStreamSource(stream);
        const node = ctx.createScriptProcessor(4096, 1, 1);
        const chunks: Float32Array[] = [];
        const start = performance.now();
        let heard = false;
        let lastLoud = start;

        const finish = (keep: boolean, reason: 'silence' | 'aborted' = 'silence') => {
          if (finished) return;
          finished = true;
          node.disconnect();
          source.disconnect();
          stream.getTracks().forEach((t) => t.stop());
          void ctx.close();
          if (!keep) return resolve({ ok: false, reason });
          if (!heard) return resolve({ ok: false, reason: 'silence' });
          resolve({ ok: true, wavBase64: encodeWav(chunks, ctx.sampleRate) });
        };
        stopFn = () => finish(true);
        abortFn = () => finish(false, 'aborted');

        node.onaudioprocess = (e) => {
          const data = new Float32Array(e.inputBuffer.getChannelData(0));
          chunks.push(data);
          let sum = 0;
          for (const v of data) sum += v * v;
          const rms = Math.sqrt(sum / data.length);
          const now = performance.now();
          if (rms > config.voice_rms_threshold) {
            heard = true;
            lastLoud = now;
          }
          if (heard && now - lastLoud > config.voice_silence_ms) finish(true);
          else if (!heard && now - start > config.voice_wait_ms) finish(true);
          else if (now - start > config.voice_max_ms) finish(true);
        };
        source.connect(node);
        node.connect(ctx.destination);
      })
      .catch((e: DOMException) => {
        finished = true;
        resolve({ ok: false, reason: e?.name === 'NotAllowedError' || e?.name === 'SecurityError' ? 'denied' : 'unsupported' });
      });
  });
  return { result, stop: () => stopFn(), abort: () => abortFn() };
}

/** PCM float ← WAV 16-bit بـ 16kHz (أصغر حجم يفضل مفهوم). */
export function encodeWav(chunks: Float32Array[], rate: number): string {
  const total = chunks.reduce((n, c) => n + c.length, 0);
  const merged = new Float32Array(total);
  let off = 0;
  for (const c of chunks) {
    merged.set(c, off);
    off += c.length;
  }
  const ratio = rate / TARGET_RATE;
  const outLen = Math.floor(total / ratio);
  const buf = new ArrayBuffer(44 + outLen * 2);
  const v = new DataView(buf);
  const str = (o: number, s: string) => { for (let i = 0; i < s.length; i++) v.setUint8(o + i, s.charCodeAt(i)); };
  str(0, 'RIFF');
  v.setUint32(4, 36 + outLen * 2, true);
  str(8, 'WAVE');
  str(12, 'fmt ');
  v.setUint32(16, 16, true);
  v.setUint16(20, 1, true);
  v.setUint16(22, 1, true);
  v.setUint32(24, TARGET_RATE, true);
  v.setUint32(28, TARGET_RATE * 2, true);
  v.setUint16(32, 2, true);
  v.setUint16(34, 16, true);
  str(36, 'data');
  v.setUint32(40, outLen * 2, true);
  for (let i = 0; i < outLen; i++) {
    const s = Math.max(-1, Math.min(1, merged[Math.floor(i * ratio)]));
    v.setInt16(44 + i * 2, s < 0 ? s * 0x8000 : s * 0x7fff, true);
  }
  const bytes = new Uint8Array(buf);
  let bin = '';
  for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(bin);
}
