// فحص جودة اللقطة قبل القراية أو الإرسال، منقول من app/lib/vision/frame_quality.dart.
// الحدود من نفس ملف التطبيق (app/assets/config/quality.json).
import q from '../../../app/assets/config/quality.json';

export type FrameProblem = 'covered' | 'dark' | 'blurry';

export interface FrameStats { mean: number; std: number; sharpness: number }

/** [gray]: الإضاءة (0..255) لصورة صغيرة w×h. */
export function frameStats(gray: Float32Array, w: number, h: number): FrameStats {
  if (w < 3 || h < 3) return { mean: 0, std: 0, sharpness: 0 };
  let sum = 0;
  for (const v of gray) sum += v;
  const mean = sum / gray.length;
  let sq = 0;
  for (const v of gray) sq += (v - mean) * (v - mean);
  let lapSum = 0, lapSq = 0, n = 0;
  for (let y = 1; y < h - 1; y++) {
    for (let x = 1; x < w - 1; x++) {
      const i = y * w + x;
      const lap = gray[i - 1] + gray[i + 1] + gray[i - w] + gray[i + w] - 4 * gray[i];
      lapSum += lap;
      lapSq += lap * lap;
      n++;
    }
  }
  const lapMean = lapSum / n;
  return { mean, std: Math.sqrt(sq / gray.length), sharpness: lapSq / n - lapMean * lapMean };
}

export function checkStats(st: FrameStats): FrameProblem | null {
  if (st.mean < q.covered_mean && st.std < q.covered_std) return 'covered';
  if (st.mean < q.dark_mean) return 'dark';
  if (st.sharpness < q.blur_variance) return 'blurry';
  return null;
}

export function checkCanvas(c: HTMLCanvasElement): FrameProblem | null {
  const size = q.sample_size;
  const scale = size / Math.max(c.width, c.height);
  const w = Math.max(1, Math.round(c.width * scale));
  const h = Math.max(1, Math.round(c.height * scale));
  const small = document.createElement('canvas');
  small.width = w;
  small.height = h;
  const ctx = small.getContext('2d', { willReadFrequently: true })!;
  ctx.drawImage(c, 0, 0, w, h);
  const d = ctx.getImageData(0, 0, w, h).data;
  const gray = new Float32Array(w * h);
  for (let i = 0; i < gray.length; i++) gray[i] = 0.299 * d[i * 4] + 0.587 * d[i * 4 + 1] + 0.114 * d[i * 4 + 2];
  return checkStats(frameStats(gray, w, h));
}

export const qualityPhraseKey: Record<FrameProblem, string> = {
  covered: 'qualityCovered',
  dark: 'qualityDark',
  blurry: 'qualityBlurry',
};
