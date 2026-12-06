import { describe, expect, it } from 'vitest';
import { decodeYolo, letterbox, modelBoxToFrame } from '../../src/money/decode';
import { Box, MoneyLogic, type Detection } from '../../src/money/logic';
import { egyptianNumber, moneyPhrase } from '../../src/money/phrases';
import { moneySettings } from '../../src/money/settings';

const s = moneySettings();
const idx = (value: number, polymer = false) =>
  s.classes.findIndex((c) => c.value === value && c.id.includes(polymer ? 'polymer' : 'paper'));
const det = (value: number, conf: number, box = new Box(0.2, 0.2, 0.5, 0.6)): Detection => ({ classIndex: idx(value), confidence: conf, box });
const left = new Box(0.05, 0.2, 0.4, 0.7);
const right = new Box(0.55, 0.2, 0.95, 0.7);

function run(logic: MoneyLogic, frames: Detection[][], start = 0, step = 0.15) {
  const out = [];
  let t = start;
  for (const f of frames) {
    out.push(...logic.update(f, t));
    t += step;
  }
  return { out, t };
}

describe('money logic', () => {
  it('says one confident note once', () => {
    const logic = new MoneyLogic(s);
    const { out } = run(logic, Array(10).fill([det(50, 0.95)]));
    expect(out).toEqual([{ kind: 'scene', values: [50] }]);
    expect(moneyPhrase(out[0])).toBe('دي خمسين جنيه');
  });

  it('two notes of the same value: one sentence with count and total', () => {
    const logic = new MoneyLogic(s);
    const { out } = run(logic, Array(8).fill([det(20, 0.95, left), det(20, 0.96, right)]));
    expect(out).toEqual([{ kind: 'scene', values: [20, 20] }]);
    expect(moneyPhrase(out[0])).toContain('ورقتين');
    expect(moneyPhrase(out[0])).toContain('أربعين');
  });

  it('three different notes sorted high to low', () => {
    const logic = new MoneyLogic(s);
    const mid = new Box(0.42, 0.75, 0.6, 0.95);
    const { out } = run(logic, Array(8).fill([det(5, 0.95, left), det(100, 0.95, right), det(10, 0.93, mid)]));
    expect(out).toEqual([{ kind: 'scene', values: [100, 10, 5] }]);
  });

  it('unsure between thresholds says move closer, never a value', () => {
    const logic = new MoneyLogic(s);
    const { out } = run(logic, Array(20).fill([det(50, 0.75)]));
    expect(out.some((x) => x.kind === 'scene')).toBe(false);
    expect(out).toContainEqual({ kind: 'unsureCloser', otherBill: false });
  });

  it('below noise stays quiet', () => {
    const logic = new MoneyLogic(s);
    const { out } = run(logic, Array(20).fill([det(50, 0.3)]));
    expect(out).toEqual([]);
  });

  it('Gemini confirmation of the same value makes it speak', () => {
    const logic = new MoneyLogic(s);
    const { t } = run(logic, Array(5).fill([det(200, 0.8)]));
    const c = logic.unsureCandidates()[0];
    expect(c.value).toBe(200);
    logic.confirm(c.id, 200, t);
    const { out } = run(logic, [[det(200, 0.8)]], t + 0.1);
    expect(out).toEqual([{ kind: 'scene', values: [200] }]);
  });

  it('Gemini answer arriving after the note changed is ignored', () => {
    const logic = new MoneyLogic(s);
    let r = run(logic, Array(5).fill([det(50, 0.8)]));
    const c = logic.unsureCandidates()[0];
    r = run(logic, Array(5).fill([det(100, 0.8)]), r.t); // اتبدّلت في نفس المكان
    logic.confirm(c.id, 50, r.t);
    r = run(logic, Array(3).fill([det(100, 0.8)]), r.t);
    expect(r.out.some((x) => x.kind === 'scene')).toBe(false);
  });

  it('count mode: adds a presentation once, waits for empty camera', () => {
    const logic = new MoneyLogic(s);
    logic.startCount();
    let r = run(logic, Array(8).fill([det(50, 0.95)]));
    expect(r.out.filter((x) => x.kind === 'count')).toEqual([{ kind: 'count', total: 50, values: [50] }]);
    r = run(logic, Array(20).fill([]), r.t);
    expect(r.out).toContainEqual({ kind: 'countReady' });
    r = run(logic, Array(8).fill([det(20, 0.95)]), r.t);
    expect(r.out.filter((x) => x.kind === 'count')).toEqual([{ kind: 'count', total: 70, values: [20] }]);
    expect(logic.endCount()).toBe(70);
  });

  it('polymer and paper of the same value count as the same value', () => {
    const logic = new MoneyLogic(s);
    const { out } = run(logic, Array(8).fill([{ classIndex: idx(10, true), confidence: 0.95, box: left }]));
    expect(out).toEqual([{ kind: 'scene', values: [10] }]);
  });
});

describe('egyptian numbers', () => {
  it.each([
    [0, 'صفر'],
    [25, 'خمسة وعشرين'],
    [200, 'ميتين'],
    [1000, 'ألف'],
    [2050, 'ألفين وخمسين'],
  ])('%i', (n, text) => expect(egyptianNumber(n)).toBe(text));

  it('every amount up to 1000 has words', () => {
    for (let n = 0; n <= 1000; n++) expect(egyptianNumber(n)).not.toMatch(/\d/);
  });
});

describe('yolo decode', () => {
  it('takes the best class, drops low scores, removes duplicates', () => {
    const anchors = 3, classes = 9;
    const out = new Float32Array((4 + classes) * anchors);
    const set = (a: number, box: number[], cls: number, score: number) => {
      box.forEach((v, i) => (out[i * anchors + a] = v));
      out[(4 + cls) * anchors + a] = score;
    };
    set(0, [0.5, 0.5, 0.2, 0.2], 3, 0.9);
    set(1, [0.51, 0.5, 0.2, 0.2], 3, 0.8); // نفس الورقة
    set(2, [0.1, 0.1, 0.05, 0.05], 1, 0.2); // تحت الحد
    const d = decodeYolo(out, classes, 0.4, 0.7);
    expect(d).toHaveLength(1);
    expect(d[0].classIndex).toBe(3);
  });

  it('maps a letterboxed box back to the frame', () => {
    const lb = letterbox(1280, 720, 640);
    const b = modelBoxToFrame(new Box(0, lb.padY / 640, 1, (lb.padY + lb.newH) / 640), lb, 640);
    expect(b.left).toBeCloseTo(0);
    expect(b.top).toBeCloseTo(0);
    expect(b.bottom).toBeCloseTo(1);
  });
});
