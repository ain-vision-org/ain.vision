import { describe, expect, it } from 'vitest';
import { Speaker, type Synth } from '../../src/speech/speaker';

function fake() {
  const spoken: string[] = [];
  const ends: (() => void)[] = [];
  const synth: Synth = {
    available: true,
    cancel: () => undefined,
    speak: (text, _rate, onEnd) => { spoken.push(text); ends.push(onEnd); },
  };
  return { synth, spoken, finishLast: () => ends[ends.length - 1](), finish: (i: number) => ends[i]() };
}

describe('speaker priorities', () => {
  it('lower priority waits until the current sentence ends', () => {
    const f = fake();
    const s = new Speaker(f.synth, () => 1, () => undefined);
    s.say('قرأت', 'user');
    s.say('النتيجة', 'answer');
    expect(f.spoken).toEqual(['قرأت']);
    f.finishLast();
    expect(f.spoken).toEqual(['قرأت', 'النتيجة']);
  });

  it('higher priority interrupts, and a cut reminder is said again after', () => {
    const f = fake();
    const s = new Speaker(f.synth, () => 1, () => undefined);
    s.say('ميعاد الدوا', 'reminder');
    s.say('كلام المستخدم', 'user');
    expect(f.spoken).toEqual(['ميعاد الدوا', 'كلام المستخدم']);
    f.finishLast();
    expect(f.spoken[2]).toBe('ميعاد الدوا');
  });

  it('a late end of a cancelled sentence does not unlock lower priorities', () => {
    const f = fake();
    const s = new Speaker(f.synth, () => 1, () => undefined);
    s.say('أول', 'user');
    s.say('تاني', 'user');
    f.finish(0); // نهاية «أول» وصلت متأخرة
    s.say('دي خمسين جنيه', 'money');
    expect(f.spoken).toEqual(['أول', 'تاني']);
  });

  it('only the latest money sentence waits', () => {
    const f = fake();
    const s = new Speaker(f.synth, () => 1, () => undefined);
    s.say('كلام', 'user');
    s.say('دي خمسة جنيه', 'money');
    s.say('دي عشرة جنيه', 'money');
    f.finishLast();
    expect(f.spoken).toEqual(['كلام', 'دي عشرة جنيه']);
  });

  it('without an Arabic voice the text is announced by the screen reader', () => {
    const shown: [string, boolean][] = [];
    const s = new Speaker({ available: false, cancel: () => undefined, speak: () => undefined }, () => 1, (t, a) => shown.push([t, a]));
    s.say('دي خمسين جنيه', 'money');
    expect(shown).toEqual([['دي خمسين جنيه', true]]);
  });
});

describe('speaker when the phone never reports the end', () => {
  it('moves on to the waiting sentence after the sentence time', async () => {
    const { vi } = await import('vitest');
    vi.useFakeTimers();
    const spoken: string[] = [];
    const s = new Speaker({ available: true, cancel: () => undefined, speak: (t) => void spoken.push(t) }, () => 1, () => undefined);
    s.say('بشوفهالك', 'user');
    s.say('مكتوب: بانادول 500 مجم', 'answer');
    expect(spoken).toEqual(['بشوفهالك']);
    vi.advanceTimersByTime(10_000);
    expect(spoken).toEqual(['بشوفهالك', 'مكتوب: بانادول 500 مجم']);
    vi.useRealTimers();
  });

  it('shows a waiting sentence on screen right away', () => {
    const shown: string[] = [];
    const s = new Speaker({ available: true, cancel: () => undefined, speak: () => undefined }, () => 1, (t) => void shown.push(t));
    s.say('بشوفهالك', 'user');
    s.say('النتيجة', 'answer');
    expect(shown).toContain('النتيجة');
  });
});
