import { readFileSync } from 'node:fs';
import { describe, expect, it, vi } from 'vitest';
import { REST_MS, resetKeyRest, withKeys } from '../../api/_keys';
import { DEFAULT_TTS_MODEL, handle, pcmToWav, trimSilence, VOICE } from '../../api/tts';
import { resolveAction } from '../../src/assistant/intent';

const req = (text: string, origin = 'https://ain.example') =>
  new Request('https://ain.example/api/tts', { method: 'POST', body: JSON.stringify({ text }), headers: { origin, host: 'ain.example' } });
const audio = (status = 200) =>
  vi.fn(async () => new Response(JSON.stringify({ candidates: [{ content: { parts: [{ inlineData: { mimeType: 'audio/L16;codec=pcm;rate=24000', data: btoa('\x00\x10'.repeat(100)) } }] } }] }), { status }));

describe('gemini voice', () => {
  it('model and voice follow server/settings.toml and voice/voice_config.json', () => {
    const toml = readFileSync(new URL('../../../server/settings.toml', import.meta.url), 'utf8');
    expect(toml).toMatch(new RegExp(`tts\\s*=\\s*"${DEFAULT_TTS_MODEL}"`));
    const voice = JSON.parse(readFileSync(new URL('../../../voice/voice_config.json', import.meta.url), 'utf8'));
    expect(voice.voices[0]).toBe(VOICE);
  });

  it('returns a playable WAV', async () => {
    const r = await handle(req('دي خمسين جنيه'), { GEMINI_API_KEY: 'k' }, audio());
    expect(r.headers.get('content-type')).toBe('audio/wav');
    const b = new Uint8Array(await r.arrayBuffer());
    expect(String.fromCharCode(...b.slice(0, 4))).toBe('RIFF');
  });

  it('rejects other sites and too long text', async () => {
    expect((await handle(req('x', 'https://evil.example'), { GEMINI_API_KEY: 'k' }, audio())).status).toBe(403);
    expect((await handle(req('ا'.repeat(800)), { GEMINI_API_KEY: 'k' }, audio())).status).toBe(400);
  });

  it('wav header has the right sizes', () => {
    const w = pcmToWav(new Uint8Array(10), 24000);
    expect(w.length).toBe(54);
    expect(new DataView(w.buffer).getUint32(24, true)).toBe(24000);
  });

  it('trims leading and trailing silence', () => {
    const pcm = new Uint8Array(2 * 20000);
    new DataView(pcm.buffer).setInt16(2 * 10000, 5000, true);
    expect(trimSilence(pcm).length).toBeLessThan(pcm.length);
  });
});

describe('backup keys', () => {
  it('a key that ran out is skipped for a while, then tried again', async () => {
    resetKeyRest();
    let t = 0;
    const seen: string[] = [];
    const call = async (k: string) => { seen.push(k); return new Response('', { status: k === 'a' && t < REST_MS ? 429 : 200 }); };
    await withKeys(['a', 'b'], call, () => t);
    await withKeys(['a', 'b'], call, () => t);
    expect(seen).toEqual(['a', 'b', 'b']);
    t = REST_MS + 1;
    await withKeys(['a', 'b'], call, () => t);
    expect(seen.at(-1)).toBe('a');
  });

  it('moves to the next key only when the limit is hit', async () => {
    resetKeyRest();
    const seen: string[] = [];
    const r = await withKeys(['a', 'b', 'c'], async (k) => { seen.push(k); return new Response('', { status: k === 'a' ? 429 : 200 }); });
    expect(r.status).toBe(200);
    expect(seen).toEqual(['a', 'b']);
  });

  it('a normal error does not burn the other keys', async () => {
    resetKeyRest();
    const seen: string[] = [];
    await withKeys(['a', 'b'], async (k) => { seen.push(k); return new Response('', { status: 500 }); });
    expect(seen).toEqual(['a']);
  });
});

describe('questions in «اتكلم»', () => {
  it('a general question uses Gemini\'s short answer', () => {
    expect(resolveAction('عاصمة الإمارات ايه', { transcript: 'عاصمة الإمارات ايه', intent: 'question', reminder: null, answer: 'عاصمة الإمارات أبوظبي.' }))
      .toEqual({ kind: 'answer', text: 'عاصمة الإمارات أبوظبي.' });
  });

  it('close and open camera by voice', () => {
    expect(resolveAction('ارجع').kind).toBe('close');
    expect(resolveAction('افتح الكاميرا').kind).toBe('see');
  });
});

import { apiKeys } from '../../api/_keys';
describe('up to 10 keys', () => {
  it('keeps the order and skips missing ones', () => {
    expect(apiKeys({ GEMINI_API_KEY: 'a', GEMINI_API_KEY_3: 'c', GEMINI_API_KEY_10: 'j' })).toEqual(['a', 'c', 'j']);
  });
});

import { commandPrompt } from '../../api/ai';
import { describePlace, handle as whereHandle } from '../../api/where';

describe('أنا فين', () => {
  it('street, area and city without repeats', () => {
    expect(describePlace({ road: 'شارع الهرم', suburb: 'حدائق الأهرام', city: 'الجيزة' })).toBe('شارع الهرم، حدائق الأهرام، الجيزة');
    expect(describePlace({ suburb: 'الجيزة', city: 'الجيزة' })).toBe('الجيزة');
  });

  it('asks OpenStreetMap in Arabic with our app name, and rejects other sites', async () => {
    const f = vi.fn(async () => new Response(JSON.stringify({ address: { road: 'شارع التحرير', city: 'القاهرة' } })));
    const ok = new Request('https://a.example/api/where', { method: 'POST', body: JSON.stringify({ lat: 30.04, lon: 31.23 }), headers: { origin: 'https://a.example', host: 'a.example' } });
    const r = await whereHandle(ok, f);
    expect(await r.json()).toEqual({ place: 'شارع التحرير، القاهرة' });
    const [url, init] = f.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toContain('accept-language=ar');
    expect((init.headers as Record<string, string>)['user-agent']).toContain('ain-vision');
    const bad = new Request('https://a.example/api/where', { method: 'POST', body: '{}', headers: { origin: 'https://evil.example', host: 'a.example' } });
    expect((await whereHandle(bad, f)).status).toBe(403);
  });

  it('رغي: understood by our own rules', () => {
    expect(resolveAction('انا فين دلوقتي').kind).toBe('where');
  });
});

describe('assistant remembers the conversation', () => {
  it('sends the last turns, time and today reminders to Gemini', () => {
    const p = commandPrompt(
      [{ user: 'عندي ايه النهارده', assistant: 'الدوا الساعة تسعة بالليل' }],
      { now: 'تمانية بالليل', reminders: ['الدوا الساعة تسعة بالليل'] },
    );
    expect(p).toContain('الدوا الساعة تسعة بالليل');
    expect(p).toContain('تمانية بالليل');
  });

  it('ignores junk history', () => {
    expect(() => commandPrompt('x', 5)).not.toThrow();
  });
});

import { cleanTail } from '../../api/tts';
describe('walkie-talkie noise at the end', () => {
  function pcm(parts: [number, number][]) { // [seconds, amplitude]
    const rate = 24000;
    const total = parts.reduce((n, [sec]) => n + Math.round(sec * rate), 0);
    const out = new Int16Array(total);
    let i = 0;
    for (const [sec, amp] of parts) for (let k = 0; k < Math.round(sec * rate); k++) out[i++] = amp ? Math.round(amp * Math.sin(k / 3)) : 0;
    return new Uint8Array(out.buffer);
  }
  it('drops a short loud burst after the last silence', () => {
    const before = pcm([[1, 8000], [0.2, 0], [0.3, 30000]]);
    const after = cleanTail(before);
    expect(after.length / 2 / 24000).toBeLessThan(1.25);
    expect(after.length / 2 / 24000).toBeGreaterThan(0.95);
  });
  it('drops a loud burst after a very short dip at the end', () => {
    const before = pcm([[1.5, 5000], [0.05, 500], [0.15, 25000]]);
    const after = cleanTail(before);
    expect(after.length / 2 / 24000).toBeLessThan(1.6);
    expect(after.length / 2 / 24000).toBeGreaterThan(1.4);
  });
  it('keeps loud normal speech at the end', () => {
    const before = pcm([[1.5, 5000], [0.3, 9000]]);
    expect(cleanTail(before).length).toBe(before.length);
  });
  it('keeps a real second sentence after a pause', () => {
    const before = pcm([[1, 8000], [0.3, 0], [1.2, 8000]]);
    expect(cleanTail(before).length).toBe(before.length);
  });
});
