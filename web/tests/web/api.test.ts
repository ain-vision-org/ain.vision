import { readFileSync } from 'node:fs';
import { describe, expect, it, vi } from 'vitest';
import { DEFAULT_MODEL, handle, parseMoney } from '../../api/ai';

const image = 'A'.repeat(200);
const req = (body: unknown, origin = 'https://ain.example') =>
  new Request('https://ain.example/api/ai', {
    method: 'POST',
    body: JSON.stringify(body),
    headers: { origin, host: 'ain.example' },
  });
const gemini = (text: string, status = 200) =>
  vi.fn(async () => new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text }] } }] }), { status }));

describe('gemini proxy', () => {
  it('model name follows server/settings.toml (decision 23)', () => {
    const toml = readFileSync(new URL('../../../server/settings.toml', import.meta.url), 'utf8');
    expect(toml).toMatch(new RegExp(`understand\\s*=\\s*"${DEFAULT_MODEL}"`));
  });

  it('no key: clear error, no call', async () => {
    const f = gemini('x');
    const r = await handle(req({ task: 'read', image }), {}, f);
    expect(r.status).toBe(503);
    expect(f).not.toHaveBeenCalled();
  });

  it('key goes in a header, never in the URL', async () => {
    const f = gemini('مرحبا');
    await handle(req({ task: 'read', image }), { GEMINI_API_KEY: 'secret' }, f);
    const [url, init] = f.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).not.toContain('secret');
    expect((init.headers as Record<string, string>)['x-goog-api-key']).toBe('secret');
  });

  it('reads text and maps EMPTY to nothing', async () => {
    let r = await handle(req({ task: 'read', image }), { GEMINI_API_KEY: 'k' }, gemini('باراسيتامول 500 مجم'));
    expect(await r.json()).toEqual({ text: 'باراسيتامول 500 مجم' });
    r = await handle(req({ task: 'scene', image }), { GEMINI_API_KEY: 'k' }, gemini('EMPTY'));
    expect(await r.json()).toEqual({ text: '' });
  });

  it('rate limit becomes busy', async () => {
    const r = await handle(req({ task: 'read', image }), { GEMINI_API_KEY: 'k' }, gemini('', 429));
    expect(r.status).toBe(429);
  });

  it('rejects unknown tasks and tiny images', async () => {
    expect((await handle(req({ task: 'chat', image }), { GEMINI_API_KEY: 'k' }, gemini('x'))).status).toBe(400);
    expect((await handle(req({ task: 'read', image: 'x' }), { GEMINI_API_KEY: 'k' }, gemini('x'))).status).toBe(400);
  });

  it('rejects requests from other sites', async () => {
    const f = gemini('x');
    const r = await handle(req({ task: 'read', image }, 'https://evil.example'), { GEMINI_API_KEY: 'k' }, f);
    expect(r.status).toBe(403);
    expect(f).not.toHaveBeenCalled();
  });

  it('money answer only accepts real Egyptian values', () => {
    expect(parseMoney('{"value": 50}')).toBe(50);
    expect(parseMoney('```json\n{"value": null}\n```')).toBeNull();
    expect(parseMoney('{"value": 75}')).toBeNull();
    expect(parseMoney('خمسين')).toBeNull();
  });
});

import { parseCommand } from '../../api/ai';

describe('voice command answer from Gemini', () => {
  it('keeps only known intents and valid times', () => {
    expect(parseCommand('{"transcript":"اقرا","intent":"read","reminder":null}')).toEqual({ transcript: 'اقرا', intent: 'read', reminder: null, answer: null });
    expect(parseCommand('{"transcript":"x","intent":"hack","reminder":null}').intent).toBe('unknown');
    expect(parseCommand('{"transcript":"x","intent":"reminder","reminder":{"name":"الدوا","hour":25,"minute":0,"daily":true}}').reminder)
      .toEqual({ name: 'الدوا', hour: null, minute: 0, daily: true });
    expect(parseCommand('مش JSON').intent).toBe('unknown');
  });
});
