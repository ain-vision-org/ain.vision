// منطق الفلوس في «شوف» (docs/analysis/06-money-logic.md 9.1)، منقول من app/lib/money/money_logic.dart
// زي ما هو: من غير كاميرا ولا موديل ولا صوت، عشان يتختبر بنتايج وهمية.
import type { MoneySettings } from './settings';

export class Box {
  constructor(public left: number, public top: number, public right: number, public bottom: number) {}
  static whole = new Box(0, 0, 1, 1);
  get width() { return Math.max(0, this.right - this.left); }
  get height() { return Math.max(0, this.bottom - this.top); }
  get area() { return this.width * this.height; }
  get centerX() { return (this.left + this.right) / 2; }
  get centerY() { return (this.top + this.bottom) / 2; }
  contains(x: number, y: number) { return x >= this.left && x <= this.right && y >= this.top && y <= this.bottom; }
  iou(o: Box) {
    const w = Math.min(this.right, o.right) - Math.max(this.left, o.left);
    const h = Math.min(this.bottom, o.bottom) - Math.max(this.top, o.top);
    if (w <= 0 || h <= 0) return 0;
    const inter = w * h;
    const union = this.area + o.area - inter;
    return union <= 0 ? 0 : inter / union;
  }
}

export interface Detection {
  classIndex: number;
  confidence: number;
  box: Box;
}

export type MoneySpeech =
  | { kind: 'scene'; values: number[] }
  | { kind: 'unsureCloser'; otherBill: boolean }
  | { kind: 'unsureTip'; otherBill: boolean }
  | { kind: 'nothing' }
  | { kind: 'count'; total: number; values: number[] }
  | { kind: 'countReady' };

interface Look { value: number | null; confidence: number }

class Bill {
  lastSeen = 0;
  seenNow = false;
  missed = 0;
  window: Look[] = [];
  saidValue: number | null = null;
  fresh = false;
  refArea = 0;
  shrunkFrames = 0;
  unsureSince: number | null = null;
  constructor(public id: number, public box: Box) {}

  represent() {
    this.window = [];
    this.fresh = true;
    this.unsureSince = null;
  }

  collecting(s: MoneySettings) {
    return this.seenNow && this.window.length < s.averageFrames && (this.saidValue === null || this.fresh);
  }

  verdict(s: MoneySettings): { value: number | null; average: number } | null {
    if (this.window.length < s.averageFrames) return null;
    const sums = new Map<number | null, number>();
    for (const l of this.window) sums.set(l.value, (sums.get(l.value) ?? 0) + l.confidence);
    let best: [number | null, number] | null = null;
    for (const e of sums) if (best === null || e[1] > best[1]) best = e;
    return { value: best![0], average: best![1] / this.window.length };
  }
}

/** [now] بالثواني من أي نقطة ثابتة، عشان الاختبارات تتحكم في الوقت. */
export class MoneyLogic {
  private bills: Bill[] = [];
  private nextId = 1;
  private countTotal: number | null = null;
  private presentationCounted = false;
  private emptySince: number | null = null;
  private emptyFrames = 0;
  private pendingSince: number | null = null;
  private lastValues: number[] | null = null;
  private lastSpoke: number | null = null;
  private lastUnsure: number | null = null;

  constructor(private s: MoneySettings) {}

  get counting() { return this.countTotal !== null; }

  startCount() {
    this.countTotal = 0;
    this.presentationCounted = false;
    this.reset();
  }

  endCount(): number {
    const total = this.countTotal ?? 0;
    this.countTotal = null;
    this.presentationCounted = false;
    this.reset();
    return total;
  }

  /** الورق اللي لسه مش متأكد منه (للمراجعة بـ Gemini): أعلى فئة ومكانها ومتوسطها. */
  unsureCandidates(): { id: number; value: number; average: number; box: Box }[] {
    const out: { id: number; value: number; average: number; box: Box }[] = [];
    for (const b of this.bills) {
      if (b.saidValue !== null || !b.seenNow) continue;
      const v = b.verdict(this.s);
      if (!v || v.value === null || v.average >= this.s.high) continue;
      out.push({ id: b.id, value: v.value, average: v.average, box: b.box });
    }
    return out;
  }

  update(detections: Detection[], now: number): MoneySpeech[] {
    const s = this.s;
    const found = detections.filter(
      (d) => d.classIndex >= 0 && d.classIndex < s.classes.length && d.confidence >= s.noise,
    );

    const pairs: [number, Bill, number][] = [];
    for (const b of this.bills) {
      found.forEach((d, i) => {
        const iou = b.box.iou(d.box);
        if (iou >= s.matchIou || b.box.contains(d.box.centerX, d.box.centerY)) pairs.push([iou, b, i]);
      });
    }
    pairs.sort((p, q) => q[0] - p[0]);
    const usedBills = new Set<Bill>();
    const usedDet = new Set<number>();
    for (const b of this.bills) b.seenNow = false;
    for (const [, bill, i] of pairs) {
      if (usedBills.has(bill) || usedDet.has(i)) continue;
      usedBills.add(bill);
      usedDet.add(i);
      this.see(bill, found[i], now);
    }
    found.forEach((d, i) => {
      if (usedDet.has(i)) return;
      const bill = new Bill(this.nextId++, d.box);
      this.bills.push(bill);
      this.see(bill, d, now);
    });
    for (const b of this.bills) if (!b.seenNow) b.missed++;

    this.bills = this.bills.filter((b) => now - b.lastSeen <= s.goneAfter);

    for (const b of this.bills) {
      if (!b.seenNow) {
        b.unsureSince = null;
        continue;
      }
      this.judge(b, now);
    }

    if (!this.counting) return this.speak(now);
    const group = this.countPresentation(now, found.length > 0);
    return [...(group ? [group] : []), ...this.speak(now).filter((x) => x.kind !== 'scene')];
  }

  /** الضغطة على الشاشة: النتيجة الحالية على طول. */
  repeat(now: number): MoneySpeech[] {
    if (this.counting) return [{ kind: 'count', total: this.countTotal!, values: [] }];
    const values = this.sceneValues();
    const unsure = this.unsureBills(false, now);
    const out: MoneySpeech[] = [];
    if (values.length) out.push({ kind: 'scene', values });
    if (unsure.length) out.push(this.unsureSpeech(unsure, values.length > 0));
    if (values.length) {
      this.lastValues = values;
      this.lastSpoke = now;
      this.pendingSince = null;
    }
    if (unsure.length) this.lastUnsure = now;
    if (!out.length) out.push({ kind: 'nothing' });
    return out;
  }

  reset() {
    this.bills = [];
    this.emptySince = null;
    this.emptyFrames = 0;
    this.pendingSince = null;
    this.lastValues = null;
    this.lastSpoke = null;
    this.lastUnsure = null;
  }

  /**
   * Gemini أكّد نفس قيمة الموديل للورقة [id]. بتتقال بس لو نفس الورقة لسه قدامه والموديل لسه شايفها
   * بنفس القيمة (YOLO هو الوحيد اللي يحدد القيمة، Gemini بيأكّد بس).
   */
  confirm(id: number, value: number, now: number) {
    const b = this.bills.find((x) => x.id === id);
    if (!b || b.saidValue !== null || !b.seenNow || b.verdict(this.s)?.value !== value) return;
    b.saidValue = value;
    b.fresh = false;
    b.refArea = b.box.area;
    b.unsureSince = null;
    this.pendingSince ??= now;
  }

  private countPresentation(now: number, hasNotes: boolean): MoneySpeech | null {
    const s = this.s;
    if (this.presentationCounted) {
      if (hasNotes) {
        this.emptySince = null;
        this.emptyFrames = 0;
      } else {
        this.emptySince ??= now;
        this.emptyFrames++;
        if (this.emptyFrames >= s.averageFrames && now - this.emptySince >= s.goneAfter) {
          this.reset();
          this.presentationCounted = false;
          return { kind: 'countReady' };
        }
      }
      return null;
    }
    const values = this.bills
      .filter((b) => b.seenNow && !b.fresh && b.saidValue !== null)
      .map((b) => b.saidValue!)
      .sort((a, b) => b - a);
    if (!values.length) return null;
    const pending = this.pendingSince;
    if (pending !== null && now - pending < s.sceneSettle && this.bills.some((b) => b.collecting(s))) return null;
    const total = values.reduce((a, v) => a + v, this.countTotal!);
    this.countTotal = total;
    this.presentationCounted = true;
    return { kind: 'count', total, values };
  }

  private see(b: Bill, d: Detection, now: number) {
    const s = this.s;
    const missed = b.missed;
    b.missed = 0;
    b.seenNow = true;
    b.lastSeen = now;
    b.box = d.box;
    const said = b.saidValue !== null;
    if (said && missed >= s.flipMissedFrames) b.represent();
    if (said && b.refArea > 0 && d.box.area < s.flipAreaRatio * b.refArea) {
      b.represent();
      if (++b.shrunkFrames <= s.averageFrames) return;
      b.refArea = d.box.area;
    }
    b.shrunkFrames = 0;
    b.window.push({ value: s.classes[d.classIndex].value, confidence: d.confidence });
    if (b.window.length > s.averageFrames) b.window.shift();
    if (said && !b.fresh) b.refArea = 0.8 * b.refArea + 0.2 * d.box.area;
  }

  private judge(b: Bill, now: number) {
    const v = b.verdict(this.s);
    if (!v) return;
    if (v.value === null) {
      b.unsureSince = null;
      return;
    }
    if (v.average >= this.s.high) {
      const changed = b.saidValue === null || b.saidValue !== v.value || b.fresh;
      b.unsureSince = null;
      if (!changed) return;
      if (b.saidValue === null || b.fresh) b.refArea = b.box.area;
      b.saidValue = v.value;
      b.fresh = false;
      this.pendingSince ??= now;
      return;
    }
    if (b.saidValue === null) b.unsureSince ??= now;
  }

  private speak(now: number): MoneySpeech[] {
    const s = this.s;
    const out: MoneySpeech[] = [];
    const pending = this.pendingSince;
    if (pending !== null) {
      const waiting = this.bills.some((b) => b.collecting(s));
      if (!(waiting && now - pending < s.sceneSettle)) {
        const values = this.sceneValues();
        const last = this.lastSpoke;
        if (!values.length) {
          this.pendingSince = null;
        } else if (sameValues(values, this.lastValues) && last !== null && now - last < s.repeatCooldown) {
          // نفس المشهد اتقال من شوية: يستنى المهلة.
        } else {
          this.pendingSince = null;
          out.push({ kind: 'scene', values });
          this.lastValues = values;
          this.lastSpoke = now;
        }
      }
    }
    const unsure = this.unsureBills(true, now);
    if (unsure.length) {
      const last = this.lastUnsure;
      if (last === null || now - last >= s.unsureRepeat) {
        out.push(this.unsureSpeech(unsure, this.sceneValues().length > 0));
        this.lastUnsure = now;
      }
    }
    return out;
  }

  private sceneValues(): number[] {
    return this.bills
      .filter((b) => b.missed < this.s.flipMissedFrames && b.saidValue !== null)
      .map((b) => b.saidValue!)
      .sort((a, b) => b - a);
  }

  private unsureBills(held: boolean, now: number): Bill[] {
    return this.bills.filter((b) => {
      if (b.saidValue !== null) return false;
      const v = b.verdict(this.s);
      if (!v || v.value === null || v.average >= this.s.high) return false;
      if (held && (!b.seenNow || b.unsureSince === null || now - b.unsureSince < this.s.unsureHold)) return false;
      return true;
    });
  }

  private unsureSpeech(unsure: Bill[], otherBill: boolean): MoneySpeech {
    const top = Math.max(...unsure.map((b) => b.verdict(this.s)!.average));
    return top >= this.s.low ? { kind: 'unsureCloser', otherBill } : { kind: 'unsureTip', otherBill };
  }
}

function sameValues(a: number[], b: number[] | null) {
  return b !== null && a.length === b.length && a.every((v, i) => v === b[i]);
}
