// الشاشات (قرار 25 + طلب صاحب المشروع 6 ديسمبر):
// الرئيسية فيها «شوف» و«اتكلم» والبار اللي تحت (الرئيسية، تذكيراتي، الإعدادات).
// «شوف»: الكاميرا والفلوس لوحدها، وضغطة في أي حتة = اتكلم (اقرا، اوصف، معايا كام…).
// «اتكلم»: مواعيد النهارده، وبيسمع على طول: تذكيرات وأي سؤال.
import { askAi, askAiCommand, type AiFailure, type ChatContext, type VoiceCommandResult } from './ai/gemini';
import { resolveAction, type Action } from './assistant/intent';
import config from './config.json';
import { MoneyDetector } from './money/detector';
import { MoneyLogic, type MoneySpeech } from './money/logic';
import { egyptianNumber, moneyPhrase } from './money/phrases';
import { moneySettings } from './money/settings';
import { ReminderScheduler, ReminderStore, todayReminders } from './reminders';
import type { ParsedReminder, Reminder } from './reminders/types';
import { browserStorage, Settings, type Speed } from './settings';
import { geminiSynth } from './speech/gemini-voice';
import { listenOnce, micSupported } from './speech/listen';
import { recordUtterance } from './speech/recorder';
import { browserSynth, Speaker } from './speech/speaker';
import { t } from './strings';
import { button, el } from './ui/dom';
import { icon, type IconName } from './ui/icons';
import { Camera, toJpegBase64 } from './vision/camera';
import { readLocally } from './vision/ocr';
import { checkCanvas, qualityPhraseKey } from './vision/quality';
import { whereAmI } from './where';

const storage = browserStorage();
const settings = new Settings(storage);
const money = moneySettings();
const store = new ReminderStore(storage);
const message = el('div', { className: 'message' });
message.setAttribute('role', 'status');

const online = () => navigator.onLine !== false;
const canUseAi = () => settings.consent === 'yes' && online();

// صوت Gemini المصري، ولو مش متاح: صوت الموبايل.
const speaker = new Speaker(
  geminiSynth(browserSynth(), () => settings.consent === 'yes'),
  () => settings.rate,
  (text: string, announce: boolean) => {
    message.textContent = text;
    message.setAttribute('aria-live', announce ? 'assertive' : 'off');
  },
);

let root: HTMLElement;
let leaveScreen: (() => void) | null = null;
const detector = new MoneyDetector(money);

type Tab = 'home' | 'reminders' | 'settings';

function show(screen: HTMLElement, onLeave: (() => void) | null = null, tab: Tab | null = null) {
  leaveScreen?.();
  leaveScreen = onLeave;
  const parts: HTMLElement[] = [screen];
  if (tab) parts.push(bottomBar(tab));
  root.replaceChildren(...parts);
  (screen.querySelector('h1') as HTMLElement | null)?.focus();
}

/** زرار الرجوع في الموبايل بيرجّع للرئيسية. */
function enter(name: string) {
  history.pushState({ ain: name }, '');
}
window.addEventListener('popstate', () => home());

function bottomBar(current: Tab): HTMLElement {
  const tabs: [Tab, string, IconName, () => void][] = [
    ['home', 'tabHome', 'home', home],
    ['reminders', 'tabReminders', 'alarm', remindersScreen],
    ['settings', 'tabSettings', 'settings', settingsScreen],
  ];
  return el('nav', { className: 'bottombar' },
    ...tabs.map(([tab, key, ic, go]) => {
      const b = button('', () => { if (tab !== current) { if (tab !== 'home') enter(tab); go(); } }, tab === current ? 'active' : '');
      b.append(icon(ic, 32), el('span', { textContent: t(key) }));
      b.setAttribute('aria-label', t(key));
      if (tab === current) b.setAttribute('aria-current', 'page');
      return b;
    }),
  );
}

function aiFailText(r: AiFailure) {
  return t(r === 'busy' ? 'webAiBusy' : r === 'offline' ? 'webNeedsInternet' : 'webAiFailed');
}

function beep() {
  try {
    const ctx = new AudioContext();
    const o = ctx.createOscillator();
    const g = ctx.createGain();
    o.frequency.value = 880;
    g.gain.value = 0.15;
    o.connect(g).connect(ctx.destination);
    o.start();
    o.stop(ctx.currentTime + 0.12);
    o.onended = () => void ctx.close();
  } catch {
    // مفيش صوت: الهزّة كفاية.
  }
  navigator.vibrate?.(60);
}

function timeWords(hour: number, minute: number) {
  const h = hour % 12 === 0 ? 12 : hour % 12;
  const time = minute === 0 ? egyptianNumber(h) : `${h}:${String(minute).padStart(2, '0')}`;
  return { time, period: t(hour >= 12 ? 'voicePm' : 'voiceAm') };
}

// ───────────── السماع: ضغطة واحدة = جملة واحدة (قرار 26). Gemini بيسمع، ولو مش متاح: مايك كروم.

type Heard = { text: string; ai: VoiceCommandResult | null };

class Ear {
  private current: { stop: () => void; abort: () => void } | null = null;
  get listening() { return this.current !== null; }
  stop() { this.current?.stop(); }
  abort() { this.current?.abort(); }

  async hear(chat: ChatContext | null = null): Promise<Heard | null> {
    message.textContent = t('webListeningShown');
    beep();
    if (canUseAi()) {
      const rec = recordUtterance();
      this.current = rec;
      const r = await rec.result;
      this.current = null;
      if (!r.ok) {
        if (r.reason === 'denied') speaker.say(t('webMicDenied'), 'user');
        else if (r.reason === 'silence') speaker.say(t('webTalkNotHeard'), 'user');
        else if (r.reason === 'unsupported') return this.browserHear();
        return null;
      }
      const ai = await askAiCommand(r.wavBase64, chat);
      if (!ai.ok) {
        speaker.say(ai.reason === 'busy' ? t('webAiBusy') : t('webVoiceFailed'), 'user');
        return null;
      }
      if (!ai.value.transcript) {
        speaker.say(t('webTalkNotHeard'), 'user');
        return null;
      }
      return { text: ai.value.transcript, ai: ai.value };
    }
    return this.browserHear();
  }

  private async browserHear(): Promise<Heard | null> {
    if (!micSupported()) {
      speaker.say(t('webTalkMicUnsupported'), 'user');
      return null;
    }
    const l = listenOnce();
    this.current = { stop: l.abort, abort: l.abort };
    const r = await l.result;
    this.current = null;
    if (!r.ok) {
      speaker.say(t(r.reason === 'denied' ? 'webMicDenied' : 'webTalkNotHeard'), 'user');
      return null;
    }
    return { text: r.text, ai: null };
  }
}

// ───────────── الحاجات المشتركة بين «شوف» و«اتكلم»: التذكيرات والأسئلة والوقت.

type Pending = { kind: 'add'; p: ParsedReminder } | { kind: 'delete'; r: Reminder } | null;

/** بيرجّع true لو الأمر اتعمل هنا. */
function commonAction(a: Action, heard: string, state: { pending: Pending }, onChange?: () => void): boolean {
  if (state.pending && (a.kind === 'yes' || a.kind === 'no')) {
    const p = state.pending;
    state.pending = null;
    if (a.kind === 'no') speaker.say(t('webTalkCancelled'), 'user');
    else if (p.kind === 'add') {
      store.add(p.p, new Date());
      speaker.say(t('webTalkSaved'), 'user');
    } else {
      store.remove(p.r.id);
      speaker.say(t('webTalkDeleted', { name: p.r.name }), 'user');
    }
    onChange?.();
    return true;
  }
  state.pending = null;
  switch (a.kind) {
    case 'repeat':
      speaker.repeat();
      return true;
    case 'time': {
      const now = new Date();
      const w = timeWords(now.getHours(), now.getMinutes());
      speaker.say(t('webTalkTime', { time: `${w.time} ${w.period}` }), 'user');
      return true;
    }
    case 'today': {
      const list = todayReminders(store.list(), new Date());
      if (!list.length) speaker.say(t('webTalkTodayNone'), 'user');
      else {
        const items = list.map((r) => t('webTalkTodayItem', { name: r.name, ...timeWords(r.hour, r.minute) }));
        speaker.say(t('webTalkToday', { items: items.join(t('sceneSeparator') + ' ') }), 'user');
      }
      return true;
    }
    case 'faster':
      settings.faster();
      speaker.say(t('webTalkFaster'), 'user');
      return true;
    case 'slower':
      settings.slower();
      speaker.say(t('webTalkSlower'), 'user');
      return true;
    case 'help':
      speaker.say(t('webVoiceHelp'), 'user');
      return true;
    case 'answer':
      speaker.say(a.text, 'answer');
      return true;
    case 'where':
      void sayWhere();
      return true;
    case 'reminder': {
      state.pending = { kind: 'add', p: a.reminder };
      const w = timeWords(a.reminder.hour, a.reminder.minute);
      speaker.say(t('voiceConfirmation', {
        name: a.reminder.name, time: w.time, period: w.period,
        repeat: t(a.reminder.repeat === 'daily' ? 'voiceDaily' : 'voiceOnce'),
      }), 'user');
      return true;
    }
    case 'reminder_needs_period':
      speaker.say(t('webReminderNeedPeriod', { name: a.name }), 'user');
      return true;
    case 'delete': {
      const r = store.findByName(a.name)[0];
      if (!r) speaker.say(t('webTalkNotFound', { name: a.name }), 'user');
      else {
        state.pending = { kind: 'delete', r };
        speaker.say(t('webTalkDeleteAsk', { name: r.name }), 'user');
      }
      return true;
    }
    case 'yes':
    case 'no':
    case 'unknown':
      speaker.say(`${t('webTalkHeard', { text: heard })} ${t('webVoiceHelp')}`, 'user');
      return true;
    default:
      return false;
  }
}

async function sayWhere() {
  speaker.say(t('webWhereWorking'), 'user');
  const r = await whereAmI();
  if (r.ok) return speaker.say(t(r.rough ? 'webWhereRough' : 'webWhereResult', { place: r.place }), 'answer');
  speaker.say(t(r.reason === 'denied' ? 'webWhereDenied' : r.reason === 'offline' ? 'webNeedsInternet' : 'webWhereFailed'), 'answer');
}

/** المحادثة في «اتكلم»: آخر كام جملة، في ذاكرة الصفحة بس (مش متخزنة). */
class Chat {
  private turns: { user: string; assistant: string }[] = [];
  context(): ChatContext {
    const now = new Date();
    const w = timeWords(now.getHours(), now.getMinutes());
    return {
      history: this.turns,
      now: `${w.time} ${w.period}`,
      reminders: todayReminders(store.list(), now).map((r) => t('webTalkTodayItem', { name: r.name, ...timeWords(r.hour, r.minute) })),
    };
  }
  add(user: string, assistant: string) {
    this.turns.push({ user, assistant });
    if (this.turns.length > config.chat_history_turns) this.turns.shift();
  }
}

// ───────────── أول تشغيل: الموافقة

function consentScreen(next: () => void) {
  show(el('section', { className: 'screen' },
    el('h1', { textContent: t('webConsentTitle'), tabIndex: -1 }),
    el('p', { textContent: t('webConsentText') }),
    button(t('webConsentAgree'), () => { settings.consent = 'yes'; next(); }),
    button(t('webConsentRefuse'), () => {
      settings.consent = 'no';
      speaker.say(t('webConsentRefusedNote'), 'user');
      next();
    }, 'secondary'),
  ));
}

// ───────────── الرئيسية

function bigButton(label: string, ic: IconName, primary: boolean, onClick: () => void) {
  const b = button('', onClick, primary ? 'big primary' : 'big');
  b.append(icon(ic, 72), el('span', { textContent: label }));
  b.setAttribute('aria-label', label);
  return b;
}

function home() {
  // زي التطبيق القديم: زرارين بس مالين الشاشة، من غير عنوان ظاهر. الجملة بتتقال ومش بتتكتب.
  show(el('section', { className: 'screen home' },
    el('h1', { className: 'sr', textContent: t('webAppName'), tabIndex: -1 }),
    bigButton(t('seeButton'), 'see', true, () => { enter('see'); see(); }),
    bigButton(t('talkButton'), 'mic', false, () => { enter('talk'); talk(); }),
  ), () => speaker.stop(), 'home');
  greet(t('webHomeHint'));
}

/**
 * الرئيسية بتتكلم أول ما تفتح. المتصفح مابيسمحش بصوت قبل أول لمسة في الصفحة،
 * فلو لسه مفيش لمسة: الجملة بتتكتب، وبتتقال مع أول لمسة.
 */
function greet(text: string) {
  message.textContent = text;
  const active = (navigator as Navigator & { userActivation?: { hasBeenActive: boolean } }).userActivation?.hasBeenActive;
  if (active !== false) return speaker.say(text, 'answer');
  const once = () => {
    document.removeEventListener('pointerdown', once, true);
    if (message.isConnected && message.textContent === text) speaker.say(text, 'answer');
  };
  document.addEventListener('pointerdown', once, true);
}

// ───────────── «شوف»: الكاميرا + الفلوس لوحدها + ضغطة في أي حتة = اتكلم

function see(firstAction: Action['kind'] | null = null) {
  const camera = new Camera();
  const logic = new MoneyLogic(money);
  const ear = new Ear();
  const state: { pending: Pending } = { pending: null };
  let running = true;
  let paused = false;
  let busy = false;
  let checking = false;
  const clock = () => performance.now() / 1000;

  const tap = button(t('webTapToTalk'), () => void onTap(), 'tap');
  tap.style.opacity = '0';
  // زرارين صغيرين للعرض بس: العد، والرجوع للفلوس عادي.
  const countBtn = button(t('webDemoCount'), () => {
    speaker.stop();
    if (!logic.counting) {
      logic.startCount();
      countBtn.textContent = t('webDemoCountEnd');
      speaker.say(t('moneyCountStart'), 'user');
    } else {
      countBtn.textContent = t('webDemoCount');
      speaker.say(t('moneyCountFinished', { amount: egyptianNumber(logic.endCount()) }), 'user');
    }
  });
  const moneyBtn = button(t('webDemoMoney'), () => {
    speaker.stop();
    if (logic.counting) logic.endCount();
    countBtn.textContent = t('webDemoCount');
    logic.reset();
  });
  const s = el('section', { className: 'screen see' },
    camera.video, tap,
    el('div', { className: 'panel' }, el('p', { className: 'sr', textContent: t('webTapToTalk') }), message,
      el('div', { className: 'demo' }, countBtn, moneyBtn)));

  const onVisibility = async () => {
    if (!running) return;
    if (document.hidden) {
      paused = true;
      ear.abort();
      camera.stop();
      logic.reset();
    } else if (!camera.running) {
      if ((await camera.start()) === 'ok' && running) {
        paused = busy;
        speaker.say(t('webCameraBack'), 'user');
      }
    }
  };
  document.addEventListener('visibilitychange', onVisibility);
  show(s, () => {
    running = false;
    document.removeEventListener('visibilitychange', onVisibility);
    ear.abort();
    camera.stop();
    speaker.stop();
  });

  function sayMoney(list: MoneySpeech[], priority: 'money' | 'user' = 'money') {
    if (list.length) speaker.say(list.map(moneyPhrase).join('. '), priority);
  }

  async function onTap() {
    if (ear.listening) return ear.stop();
    if (busy) return speaker.say(t('webStillWorking'), 'user');
    speaker.stop();
    paused = true;
    try {
      const heard = await ear.hear();
      if (!heard || !running) return;
      await act(resolveAction(heard.text, heard.ai), heard.text);
    } finally {
      if (!busy) paused = false;
    }
  }

  async function act(a: Action, heard: string) {
    switch (a.kind) {
      case 'read':
        return read();
      case 'describe':
        return scene();
      case 'count':
        logic.startCount();
        return speaker.say(t('moneyCountStart'), 'user');
      case 'end_count':
        if (!logic.counting) return speaker.say(t('webCountNotStarted'), 'user');
        return speaker.say(t('moneyCountFinished', { amount: egyptianNumber(logic.endCount()) }), 'user');
      case 'close':
        return history.back();
      case 'see':
        return sayMoney(logic.repeat(clock()), 'user');
      default:
        commonAction(a, heard, state);
    }
  }

  async function reviewUnsure() {
    // Gemini بيراجع بس: لو قال نفس قيمة الموديل الورقة بتتقال، غير كده تفضل «مش متأكد» (قرار ثابت).
    if (checking || !canUseAi()) return;
    const c = logic.unsureCandidates().find((x) => x.average >= money.low);
    if (!c) return;
    const frame = camera.grab(config.money_review_crop_px, c.box);
    if (!frame) return;
    checking = true;
    const r = await askAi('money', toJpegBase64(frame));
    checking = false;
    if (running && r.ok && r.value === c.value) logic.confirm(c.id, c.value, clock());
  }

  async function loop() {
    while (running) {
      if (!paused && detector.loaded) {
        const dets = await detector.detect(camera.video, camera.width, camera.height);
        if (!running) break;
        if (dets && !paused) {
          const out = logic.update(dets, clock());
          // من غير كلام زيادة: القيمة والعد بس، و«قرّب الورقة» مايتقالش لوحده.
          sayMoney(out.filter((x) => x.kind !== 'unsureCloser' && x.kind !== 'unsureTip' && x.kind !== 'nothing'));
          if (out.some((x) => x.kind === 'unsureCloser' || x.kind === 'unsureTip')) void reviewUnsure();
        }
      }
      await new Promise((r) => setTimeout(r, config.money_frame_gap_ms));
    }
  }

  async function withPhoto(work: (frame: HTMLCanvasElement) => Promise<void>) {
    if (busy) return speaker.say(t('webStillWorking'), 'user');
    busy = true;
    paused = true;
    try {
      const frame = await camera.photo(config.read_frame_px);
      if (!frame) return speaker.say(t('ocrNoFrame'), 'user');
      const problem = checkCanvas(frame);
      if (problem === 'covered' || problem === 'dark') return speaker.say(t(qualityPhraseKey[problem]), 'user');
      if (problem === 'blurry') speaker.say(t(qualityPhraseKey[problem]), 'user');
      await work(frame);
    } finally {
      busy = false;
      paused = false;
      logic.reset();
    }
  }

  async function read() {
    await withPhoto(async (frame) => {
      if (canUseAi()) {
        speaker.say(t('webAiWorking'), 'user');
        const r = await askAi('read', toJpegBase64(frame, 0.85));
        if (!running) return;
        if (r.ok) return speaker.say(r.value ? t('ocrTranscription', { text: r.value }) : t('ocrEmpty'), 'answer');
        speaker.say(r.reason === 'busy' ? t('webAiBusy') : t('webAiFailedLocal'), 'answer');
      }
      speaker.say(t('webOcrOfflineWeak'), 'answer');
      try {
        const text = await readLocally(frame);
        if (running) speaker.say(text ? t('ocrTranscription', { text }) : t('ocrEmpty'), 'answer');
      } catch {
        if (running) speaker.say(t('ocrUnavailable'), 'answer');
      }
    });
  }

  async function scene() {
    if (!canUseAi()) return speaker.say(t('webSceneNeedsAi'), 'user');
    await withPhoto(async (frame) => {
      speaker.say(t('webAiWorking'), 'user');
      const r = await askAi('scene', toJpegBase64(frame, 0.8));
      if (!running) return;
      if (!r.ok) return speaker.say(aiFailText(r.reason), 'answer');
      speaker.say(r.value ? t('webSceneResult', { text: r.value }) : t('sceneEmpty'), 'answer');
    });
  }

  void (async () => {
    const cam = await camera.start();
    if (!running) return camera.stop();
    if (cam !== 'ok') return speaker.say(t(cam === 'denied' ? 'webCameraDenied' : 'webCameraUnavailable'), 'user');
    if (!detector.loaded) {
      message.textContent = t('webLoadingModel');
      if (!(await detector.load())) return speaker.say(t('webModelFailed'), 'user');
    }
    if (!running) return;
    if (firstAction === 'read') void read();
    else if (firstAction === 'describe') void scene();
    else speaker.say(t('webSeeIntro'), 'user');
    void loop();
  })();
}

// ───────────── «اتكلم»: مواعيد النهارده + بيسمع على طول + تذكيرات وأسئلة

function talk() {
  const ear = new Ear();
  const chat = new Chat();
  const state: { pending: Pending } = { pending: null };
  let open = true;
  const list = el('ul', { className: 'list' });
  const renderToday = () => {
    const today = todayReminders(store.list(), new Date());
    list.replaceChildren(...today.map((r) => el('li', { textContent: t('webTalkTodayItem', { name: r.name, ...timeWords(r.hour, r.minute) }) })));
    if (!today.length) list.append(el('li', { textContent: t('webTalkTodayNone') }));
  };
  renderToday();

  // من غير زراير: الشاشة كلها بتسمع. ضغطة في أي حتة = اتكلم.
  const screen = el('section', { className: 'screen talk' },
    el('h1', { className: 'sr', textContent: t('talkButton'), tabIndex: -1 }),
    el('h2', { textContent: t('webTodayTitle') }),
    list,
    el('div', { className: 'talk-message' }, message),
    el('p', { className: 'talk-hint', textContent: t('webTalkTapAgain') }),
  );
  screen.setAttribute('role', 'button');
  screen.setAttribute('aria-label', t('webTalkTapAgain'));
  screen.tabIndex = 0;
  screen.addEventListener('click', () => void listen());
  screen.addEventListener('keydown', (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); void listen(); } });
  show(screen, () => {
    open = false;
    ear.abort();
    speaker.stop();
  });

  async function listen() {
    if (ear.listening) return ear.stop();
    speaker.stop();
    const heard = await ear.hear(chat.context());
    if (!heard || !open) return;
    const a = resolveAction(heard.text, heard.ai);
    if (a.kind === 'read' || a.kind === 'describe' || a.kind === 'count' || a.kind === 'see') {
      speaker.say(t('webOpeningCamera'), 'user');
      enter('see');
      return see(a.kind === 'read' || a.kind === 'describe' ? a.kind : null);
    }
    if (a.kind === 'close') return history.back();
    commonAction(a, heard.text, state, renderToday);
    chat.add(heard.text, speaker.last);
  }

  // فتح «اتكلم» نفسه ضغطة: بيسمع على طول (الصفارة بتقول إنه سامع). الشرح مكتوب، ولو المستخدم سكت بيتقال.
  void (async () => {
    await new Promise((r) => setTimeout(r, 300));
    if (!open) return;
    await listen();
    if (open && !speaker.last) speaker.say(t('webTalkIntro'), 'user');
  })();
}

// ───────────── تذكيراتي (للعيلة)

function remindersScreen() {
  const list = el('ul', { className: 'list' });
  const render = () => {
    const all = store.list().filter((r) => r.enabled).sort((a, b) => a.hour * 60 + a.minute - (b.hour * 60 + b.minute));
    list.replaceChildren(...all.map((r) => {
      const w = timeWords(r.hour, r.minute);
      return el('li', {},
        el('span', { textContent: t('webTalkTodayItem', { name: r.name, ...w }) }),
        button(t('webRemindersDelete', { name: r.name }), () => { store.remove(r.id); render(); }, 'secondary'),
      );
    }));
    if (!all.length) list.append(el('li', { textContent: t('webRemindersEmpty') }));
  };
  render();
  const notify = button(t('webReminderNotifyAllow'), async () => {
    if ('Notification' in window) await Notification.requestPermission();
    notify.hidden = !('Notification' in window) || Notification.permission !== 'default';
  }, 'secondary');
  notify.hidden = !('Notification' in window) || Notification.permission !== 'default';
  show(el('section', { className: 'screen' },
    el('h1', { textContent: t('webRemindersTitle'), tabIndex: -1 }),
    list,
    el('p', { textContent: t('webReminderNotifyAsk') }),
    notify,
  ), null, 'reminders');
}

// ───────────── الإعدادات

function settingsScreen() {
  const speeds: [Speed, string][] = [['slower', 'webSpeedSlow'], ['normal', 'webSpeedNormal'], ['faster', 'webSpeedFast']];
  const speedRow = el('div', { className: 'row', role: 'group', label: t('webSettingsSpeed') });
  const renderSpeeds = () => speedRow.replaceChildren(...speeds.map(([v, key]) => {
    const b = button(t(key), () => { settings.speed = v; renderSpeeds(); speaker.say(t(key), 'user'); }, v === settings.speed ? '' : 'secondary');
    b.setAttribute('aria-pressed', String(v === settings.speed));
    return b;
  }));
  renderSpeeds();
  const consent = button('', () => {
    settings.consent = settings.consent === 'yes' ? 'no' : 'yes';
    renderConsent();
  }, 'secondary');
  const renderConsent = () => {
    consent.textContent = `${t('webSettingsConsent')}: ${t(settings.consent === 'yes' ? 'webOn' : 'webOff')}`;
    consent.setAttribute('aria-pressed', String(settings.consent === 'yes'));
  };
  renderConsent();
  show(el('section', { className: 'screen' },
    el('h1', { textContent: t('webSettings'), tabIndex: -1 }),
    el('p', { textContent: t('webSettingsSpeed') }), speedRow,
    consent,
    el('p', { textContent: t('webConsentText') }),
    el('p', { textContent: t('webSettingsAbout') }),
    el('p', { textContent: t('webMapCredit') }),
  ), null, 'settings');
}

// ───────────── الرنّة

function ring(r: Reminder) {
  const text = t('webReminderRing', { name: r.name });
  speaker.say(text, 'reminder');
  navigator.vibrate?.([400, 200, 400, 200, 400]);
  if ('Notification' in window && Notification.permission === 'granted' && document.hidden) {
    try { new Notification(t('webAppName'), { body: text, requireInteraction: true }); } catch { /* موبايلات من غير Notification مباشر */ }
  }
  const overlay = el('div', { className: 'ring', role: 'alertdialog', label: text },
    el('h1', { textContent: text }),
    button(t('webReminderDone'), () => { overlay.remove(); speaker.stop(); }),
  );
  document.body.append(overlay);
  overlay.querySelector('button')?.focus();
}

export function start(container: HTMLElement) {
  root = container;
  history.replaceState({ ain: 'home' }, '');
  new ReminderScheduler(store, ring).start();
  if (settings.consent === null) consentScreen(home);
  else home();
}
