// مفاتيح Gemini (W08). الملفات اللي بتبدأ بـ _ مش بتبقى عنوان على Vercel.

/** المفاتيح بالترتيب: الأساسي وبعده الاحتياطيين (كل واحد من مشروع مختلف، لأن الحد على المشروع). */
export function apiKeys(env: Record<string, string | undefined>): string[] {
  return [env.GEMINI_API_KEY, env.GEMINI_API_KEY_2, env.GEMINI_API_KEY_3].filter((k): k is string => !!k);
}

/** نفس الطلب بالمفتاح اللي بعده لو اللي قبله رجّع 429 (الحد خلص). */
export async function withKeys(keys: string[], call: (key: string) => Promise<Response>): Promise<Response> {
  let last: Response | null = null;
  for (const key of keys) {
    last = await call(key);
    if (last.status !== 429) return last;
  }
  return last!;
}
