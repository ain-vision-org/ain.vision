// الكلام بصوت الموبايل العربي (speechSynthesis). لو مفيش صوت عربي، الجملة بتظهر مكتوبة ويقراها قارئ الشاشة.
// الأولويات (CLAUDE.md): كلام المستخدم > تذكير > فلوس > رد على سؤال.
// الأعلى بيقطع الأقل، والأقل بيستنى في الطابور لحد ما اللي قبله يخلص (07-live-assist: الوصف يستنى).
export type Priority = 'user' | 'reminder' | 'money' | 'answer';
const rank: Record<Priority, number> = { user: 4, reminder: 3, money: 2, answer: 1 };

/** الجزء اللي محتاجينه من speechSynthesis (الاختبارات بتدّي نسخة وهمية). */
export interface Synth {
  speak(text: string, rate: number, onEnd: () => void): void;
  cancel(): void;
  readonly available: boolean;
}

interface Item { text: string; priority: Priority }

export class Speaker {
  private current: Item | null = null;
  private token = 0;
  private queue: Item[] = [];
  last = '';

  constructor(private synth: Synth, private rate: () => number, private show: (text: string, announce: boolean) => void) {}

  say(text: string, priority: Priority = 'answer') {
    if (!text) return;
    this.last = text;
    if (!this.synth.available) {
      this.show(text, true);
      return;
    }
    const item = { text, priority };
    const cur = this.current;
    if (cur && rank[cur.priority] > rank[priority]) {
      // الفلوس بتتغيّر بسرعة: آخر جملة فلوس بس هي اللي تستنى.
      if (priority === 'money') this.queue = this.queue.filter((q) => q.priority !== 'money');
      this.queue.push(item);
      this.queue.sort((a, b) => rank[b.priority] - rank[a.priority]);
      return;
    }
    if (cur?.priority === 'reminder' && priority !== 'reminder') this.queue.unshift(cur); // التذكير مايضيعش
    this.play(item);
  }

  repeat() {
    if (this.last) this.say(this.last, 'user');
  }

  stop() {
    this.queue = [];
    this.current = null;
    this.token++;
    this.synth.cancel();
  }

  private play(item: Item) {
    const my = ++this.token;
    this.current = item;
    this.show(item.text, false);
    this.synth.cancel();
    this.synth.speak(item.text, this.rate(), () => {
      if (my !== this.token) return; // جملة قديمة اتلغت: نهايتها متأخرة ومالهاش دعوة باللي شغال دلوقتي.
      this.current = null;
      const next = this.queue.shift();
      if (next) this.play(next);
    });
  }
}

/** speechSynthesis بتاع المتصفح بصوت عربي (مصري لو موجود). */
export function browserSynth(): Synth {
  const ok = typeof speechSynthesis !== 'undefined';
  let voice: SpeechSynthesisVoice | null = null;
  const pick = () => {
    const voices = speechSynthesis.getVoices();
    voice = voices.find((v) => v.lang === 'ar-EG') ?? voices.find((v) => v.lang.toLowerCase().startsWith('ar')) ?? null;
  };
  if (ok) {
    pick();
    speechSynthesis.addEventListener?.('voiceschanged', pick);
  }
  return {
    // على أندرويد كروم أحيانًا بيرجّع قايمة أصوات فاضية، والكلام بيشتغل برضه بمحرّك الموبايل.
    // فبنتكلم طالما speechSynthesis موجود، حتى لو مالقيناش صوت عربي في القايمة.
    get available() { return ok; },
    cancel: () => { if (ok) speechSynthesis.cancel(); },
    speak(text, rate, onEnd) {
      const u = new SpeechSynthesisUtterance(text);
      if (voice) u.voice = voice;
      u.lang = voice?.lang ?? 'ar-EG';
      u.rate = rate;
      u.onend = onEnd;
      u.onerror = onEnd;
      speechSynthesis.speak(u);
    },
  };
}
