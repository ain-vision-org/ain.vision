// فك نتيجة YOLO وتجهيز الصورة، منقول من yolo_decoder.dart وframe_converter.dart.
import { Box, type Detection } from './logic';

/** الناتج [4 + عدد الفئات][anchors]: cx, cy, w, h وبعدهم ثقة كل فئة. NMS من غير ما يفرّق بين الفئات. */
export function decodeYolo(out: Float32Array, classCount: number, minConfidence: number, nmsIou: number): Detection[] {
  const anchors = Math.floor(out.length / (4 + classCount));
  const found: Detection[] = [];
  for (let a = 0; a < anchors; a++) {
    let best = -1;
    let score = 0;
    for (let c = 0; c < classCount; c++) {
      const v = out[(4 + c) * anchors + a];
      if (v > score) {
        score = v;
        best = c;
      }
    }
    if (best < 0 || score < minConfidence) continue;
    const cx = out[a], cy = out[anchors + a], w = out[2 * anchors + a], h = out[3 * anchors + a];
    found.push({ classIndex: best, confidence: score, box: new Box(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2) });
  }
  found.sort((p, q) => q.confidence - p.confidence);
  const kept: Detection[] = [];
  for (const d of found) if (kept.every((k) => k.box.iou(d.box) <= nmsIou)) kept.push(d);
  return kept;
}

export interface Letterbox { scale: number; newW: number; newH: number; padX: number; padY: number }

export function letterbox(width: number, height: number, size: number): Letterbox {
  const scale = size / Math.max(width, height);
  const newW = Math.round(width * scale);
  const newH = Math.round(height * scale);
  return { scale, newW, newH, padX: Math.floor((size - newW) / 2), padY: Math.floor((size - newH) / 2) };
}

/** صورة RGBA (size×size بعد الـ letterbox) ← مدخل الموديل NCHW من 0 لـ 1. */
export function rgbaToInput(rgba: Uint8ClampedArray, size: number): Float32Array {
  const plane = size * size;
  const out = new Float32Array(3 * plane);
  for (let i = 0; i < plane; i++) {
    out[i] = rgba[i * 4] / 255;
    out[plane + i] = rgba[i * 4 + 1] / 255;
    out[2 * plane + i] = rgba[i * 4 + 2] / 255;
  }
  return out;
}

/** مربع من الموديل ← مكانه في الصورة الأصلية من 0 لـ 1. الموديل بيطلّع 0..1 أو بكسلات. */
export function modelBoxToFrame(raw: Box, lb: Letterbox, size: number): Box {
  const unit = raw.right > 1.5 || raw.bottom > 1.5 ? 1 : size;
  const clamp = (v: number) => Math.min(1, Math.max(0, v));
  const x = (v: number) => clamp((v * unit - lb.padX) / lb.newW);
  const y = (v: number) => clamp((v * unit - lb.padY) / lb.newH);
  return new Box(x(raw.left), y(raw.top), x(raw.right), y(raw.bottom));
}
