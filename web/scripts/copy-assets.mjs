// بينسخ ملفات محرك الموديل (onnxruntime-web) لـ public/ort عشان تتخدم من موقعنا وتشتغل من غير نت بعد أول فتحة.
import { copyFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const src = join(root, 'node_modules/onnxruntime-web/dist');
const dst = join(root, 'public/ort');
mkdirSync(dst, { recursive: true });
for (const f of ['ort-wasm-simd-threaded.wasm', 'ort-wasm-simd-threaded.mjs']) copyFileSync(join(src, f), join(dst, f));
console.log('ort assets copied');
