import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { hasString } from '../../src/strings';

function files(dir: string): string[] {
  return readdirSync(dir).flatMap((f) => {
    const p = join(dir, f);
    return statSync(p).isDirectory() ? files(p) : p.endsWith('.ts') ? [p] : [];
  });
}

const src = new URL('../../src', import.meta.url).pathname;

describe('strings', () => {
  it('every t("key") used in the code exists', () => {
    for (const f of files(src)) {
      for (const m of readFileSync(f, 'utf8').matchAll(/\bt\('([A-Za-z0-9]+)'/g)) {
        expect(hasString(m[1]), `${m[1]} in ${f}`).toBe(true);
      }
    }
  });

  it('no Arabic sentences inside the screen code (they live in the strings files)', () => {
    const code = readFileSync(join(src, 'app.ts'), 'utf8').replace(/\/\/.*$/gm, '');
    const literals = [...code.matchAll(/'([^'\n]*[؀-ۿ][^'\n]*)'/g)].map((m) => m[1]);
    // المسموح: كلمات الرد بأيوه/لأ جوه regex (مش جمل بتتقال).
    expect(literals).toEqual([]);
  });
});
