// الكلام بصوت الموبايل العربي (speechSynthesis). لو مفيش صوت عربي، الجملة بتظهر مكتوبة ويقراها قارئ الشاشة.
// الأولويات (CLAUDE.md): كلام المستخدم > تذكير > فلوس > رد على سؤال. الأعلى بيقطع الأقل.
export type Priority = 'user' | 'reminder' | 'money' | 'answer';
const rank: Record<Priority, number> = { user: 4, reminder: 3, money: 2, answer: 1 };

export class Speaker {
  private voice: SpeechSynthesisVoice | null = null;
  private current: Priority | null = null;
  last = '';

  constructor(private rate: () => number, private show: (text: string, announce: boolean) => void) {
    if (typeof speechSynthesis === 'undefined') return;
    const pick = () => {
      const voices = speechSynthesis.getVoices();
      this.voice = voices.find((v) => v.lang === 'ar-EG') ?? voices.find((v) => v.lang.startsWith('ar')) ?? null;
    };
    pick();
    speechSynthesis.addEventListener?.('voiceschanged', pick);
  }

  get hasVoice() { return this.voice !== null; }

  say(text: string, priority: Priority = 'answer') {
    if (!text) return;
    this.last = text;
    const canSpeak = typeof speechSynthesis !== 'undefined' && this.voice !== null;
    this.show(text, !canSpeak);
    if (!canSpeak) return;
    if (speechSynthesis.speaking && this.current && rank[this.current] > rank[priority]) {
      return; // حاجة أهم بتتقال: الجملة دي بتظهر مكتوبة بس.
    }
    speechSynthesis.cancel();
    const u = new SpeechSynthesisUtterance(text);
    u.voice = this.voice;
    u.lang = this.voice!.lang;
    u.rate = this.rate();
    this.current = priority;
    u.onend = () => { if (this.current === priority) this.current = null; };
    speechSynthesis.speak(u);
  }

  repeat() {
    if (this.last) this.say(this.last, 'user');
  }

  stop() {
    if (typeof speechSynthesis !== 'undefined') speechSynthesis.cancel();
    this.current = null;
  }
}
