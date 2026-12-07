// قراية المكتوب جوه الموبايل (Tesseract.js، Apache-2.0). احتياطي لما Gemini مش متاح أو المستخدم مش موافق.
import type { Worker } from 'tesseract.js';
import config from '../config.json';

let worker: Promise<Worker> | null = null;

function getWorker(): Promise<Worker> {
  // لو فشل (مثلًا أول مرة من غير نت)، المرة الجاية يحاول تاني بدل ما يفضل بايظ.
  worker ??= import('tesseract.js')
    .then((m) => m.createWorker(['ara', 'eng']))
    .catch((e: unknown) => {
      worker = null;
      throw e;
    });
  return worker;
}

export async function readLocally(c: HTMLCanvasElement, timeoutMs = config.local_ocr_timeout_ms): Promise<string> {
  const w = await withTimeout(getWorker(), timeoutMs);
  const result = await withTimeout(w.recognize(c), timeoutMs);
  return cleanText(result.data.text);
}

export function cleanText(text: string): string {
  return text
    .split('\n')
    .map((l) => l.replace(/\s+/g, ' ').trim())
    .filter((l) => /[\p{L}\p{N}]{2,}/u.test(l))
    .join('. ');
}

export function withTimeout<T>(p: Promise<T>, ms: number): Promise<T> {
  return new Promise((resolve, reject) => {
    const id = setTimeout(() => reject(new Error('timeout')), ms);
    p.then((v) => { clearTimeout(id); resolve(v); }, (e) => { clearTimeout(id); reject(e); });
  });
}
