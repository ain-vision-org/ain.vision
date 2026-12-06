// مفاتيح Gemini (W08). الملفات اللي بتبدأ بـ _ مش بتبقى عنوان على Vercel.
// الترتيب: الأساسي دايمًا الأول، ولما يخلص (429) بنروح على اللي بعده.
// المفتاح اللي خلص بيتساب ربع ساعة عشان مانضيّعش وقت نسأله كل مرة.

export const REST_MS = 15 * 60 * 1000;
const restingUntil = new Map<string, number>();

/** المفاتيح بالترتيب: الأساسي وبعده الاحتياطيين (كل واحد من مشروع مختلف، لأن الحد على المشروع). */
export const MAX_KEYS = 10;

export function apiKeys(env: Record<string, string | undefined>): string[] {
  const names = ['GEMINI_API_KEY', ...Array.from({ length: MAX_KEYS - 1 }, (_, i) => `GEMINI_API_KEY_${i + 2}`)];
  return names.map((n) => env[n]).filter((k): k is string => !!k);
}

/** نفس الطلب بالمفتاح اللي بعده لو اللي قبله رجّع 429 (الحد خلص). */
export async function withKeys(keys: string[], call: (key: string) => Promise<Response>, now: () => number = Date.now): Promise<Response> {
  const awake = keys.filter((k) => (restingUntil.get(k) ?? 0) <= now());
  // لو كلهم مرتاحين، نجرّبهم برضه (يمكن الحد رجع).
  const order = awake.length ? awake : keys;
  let last: Response | null = null;
  for (const key of order) {
    last = await call(key);
    if (last.status !== 429) {
      restingUntil.delete(key);
      return last;
    }
    restingUntil.set(key, now() + REST_MS);
  }
  return last!;
}

/** للاختبارات بس. */
export function resetKeyRest() {
  restingUntil.clear();
}
