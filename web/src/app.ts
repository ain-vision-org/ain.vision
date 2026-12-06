// الشاشات (W02، قرار 25): الرئيسية فيها «شوف» و«اتكلم»، والكاميرا بتفتح في «شوف» بس.
import { askAi, askAiCommand, type AiFailure, type VoiceCommandResult } from './ai/gemini';
import { resolveAction } from './assistant/intent';
import { MoneyDetector } from './money/detector';
import { MoneyLogic, type MoneySpeech } from './money/logic';
import { egyptianNumber, moneyPhrase } from './money/phrases';
import { moneySettings } from './money/settings';
import type { ParsedReminder, Reminder } from './reminders/types';
import { browserStorage, Settings, type Speed } from './settings';
import { listenOnce, micSupported } from './speech/listen';
import { recordUtterance } from './speech/recorder';
import { browserSynth, Speaker } from './speech/speaker';
import { t } from './strings';
import config from './config.json';
import { ReminderScheduler, ReminderStore, todayReminders } from './reminders';
import { button, el } from './ui/dom';
import { Camera, toJpegBase64 } from './vision/camera';
import { readLocally } from './vision/ocr';
import { checkCanvas, qualityPhraseKey } from './vision/quality';

const storage = browserStorage();
const settings = new Settings(storage);
const money = moneySettings();
const store = new ReminderStore(storage);
const message = el('div', { className: 'message' });
message.setAttribute('role', 'status');
const speaker = new Speaker(
  browserSynth(),
  () => settings.rate,
  (text: string, announce: boolean) => {
    message.textContent = text;
    message.setAttribute('aria-live', announce ? 'assertive' : 'off');
  },
);

let root: HTMLElement;
let leaveScreen: (() => void) | null = null;
const detector = new MoneyDetector(money);

function show(screen: HTMLElement, onLeave: (() => void) | null = null) {
  leaveScreen?.();
  leaveScreen = onLeave;
  root.replaceChildren(screen);
  (screen.querySelector('h1, button') as HTMLElement | null)?.focus();
}

const online = () => navigator.onLine !== false;
const canUseAi = () => settings.consent === 'yes' && online();

function aiFailText(r: AiFailure) {
  return t(r === 'busy' ? 'webAiBusy' : r === 'offline' ? 'webNeedsInternet' : 'webAiFailed');
}

// ───────────── أول تشغيل: الموافقة

function consentScreen(next: () => void) {
  const s = el('section', { className: 'screen' },
    el('h1', { textContent: t('webConsentTitle'), tabIndex: -1 }),
    el('p', { textContent: t('webConsentText') }),
    button(t('webConsentAgree'), () => { settings.consent = 'yes'; next(); }),
    button(t('webConsentRefuse'), () => {
      settings.consent = 'no';
      speaker.say(t('webConsentRefusedNote'), 'user');
      next();
    }, 'secondary'),
  );
  show(s);
}

// ───────────── الشاشة الوحيدة: الكاميرا + الكلام بضغطة في أي حتة (طلب صاحب المشروع: من غير زراير)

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

function see() {
  const camera = new Camera();
  const logic = new MoneyLogic(money);
  let running = true;
  let paused = false;
  let busy = false;
  let checking = false;
  let listening: { stop: () => void; abort: () => void } | null = null;
  let pending: { kind: 'add'; p: ParsedReminder } | { kind: 'delete'; r: Reminder } | null = null;
  const clock = () => performance.now() / 1000;

  const hint = el('p', { className: 'sr', textContent: t('webTapToTalk') });
  const tap = button(t('webTapToTalk'), () => void onTap(), 'tap');
  tap.style.opacity = '0';
  const links = el('div', { className: 'corner' },
    el('a', { href: '#', textContent: t('webRemindersTitle'), onclick: (e: Event) => { e.preventDefault(); remindersScreen(); } }),
    el('a', { href: '#', textContent: t('webSettings'), onclick: (e: Event) => { e.preventDefault(); settingsScreen(); } }),
  );
  const s = el('section', { className: 'screen see' }, camera.video, tap, links, el('div', { className: 'panel' }, hint, message));

  const onVisibility = async () => {
    if (!running) return;
    if (document.hidden) {
      paused = true;
      listening?.abort();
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
    listening?.abort();
    camera.stop();
    speaker.stop();
  });

  function sayMoney(list: MoneySpeech[], priority: 'money' | 'user' = 'money') {
    if (list.length) speaker.say(list.map(moneyPhrase).join('. '), priority);
  }

  // ── الكلام: ضغطة واحدة = جملة واحدة (قرار 26). ضغطة تانية وهو سامع = خلّصت كلامي.
  async function onTap() {
    if (listening) return listening.stop();
    if (busy) return speaker.say(t('webStillWorking'), 'user');
    speaker.stop();
    paused = true;
    message.textContent = t('webListeningShown');
    beep();
    try {
      const transcript = await hear();
      if (transcript === null || !running) return;
      await act(transcript.text, transcript.ai);
    } finally {
      listening = null;
      if (!busy) paused = false;
    }
  }

  /** Gemini بيسمع لو فيه نت وموافقة، وإلا مايك كروم. */
  async function hear(): Promise<{ text: string; ai: VoiceCommandResult | null } | null> {
    if (canUseAi()) {
      const rec = recordUtterance();
      listening = rec;
      const r = await rec.result;
      listening = null;
      if (!r.ok) {
        if (r.reason === 'denied') speaker.say(t('webMicDenied'), 'user');
        else if (r.reason === 'silence') speaker.say(t('webTalkNotHeard'), 'user');
        else if (r.reason === 'unsupported') return browserHear();
        return null;
      }
      speaker.say(t('webAiWorking'), 'user');
      const ai = await askAiCommand(r.wavBase64);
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
    return browserHear();
  }

  async function browserHear() {
    if (!micSupported()) {
      speaker.say(t('webTalkMicUnsupported'), 'user');
      return null;
    }
    const l = listenOnce();
    listening = { stop: l.abort, abort: l.abort };
    const r = await l.result;
    listening = null;
    if (!r.ok) {
      speaker.say(t(r.reason === 'denied' ? 'webMicDenied' : 'webTalkNotHeard'), 'user');
      return null;
    }
    return { text: r.text, ai: null };
  }

  async function act(text: string, ai: VoiceCommandResult | null) {
    const a = resolveAction(text, ai);
    if (pending && (a.kind === 'yes' || a.kind === 'no')) {
      const p = pending;
      pending = null;
      if (a.kind === 'no') return speaker.say(t('webTalkCancelled'), 'user');
      if (p.kind === 'add') {
        store.add(p.p, new Date());
        return speaker.say(t('webTalkSaved'), 'user');
      }
      store.remove(p.r.id);
      return speaker.say(t('webTalkDeleted', { name: p.r.name }), 'user');
    }
    pending = null;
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
      case 'repeat':
        if (speaker.last) return speaker.repeat();
        return sayMoney(logic.repeat(clock()), 'user');
      case 'time': {
        const now = new Date();
        const w = timeWords(now.getHours(), now.getMinutes());
        return speaker.say(t('webTalkTime', { time: `${w.time} ${w.period}` }), 'user');
      }
      case 'today': {
        const list = todayReminders(store.list(), new Date());
        if (!list.length) return speaker.say(t('webTalkTodayNone'), 'user');
        const items = list.map((r) => t('webTalkTodayItem', { name: r.name, ...timeWords(r.hour, r.minute) }));
        return speaker.say(t('webTalkToday', { items: items.join(t('sceneSeparator') + ' ') }), 'user');
      }
      case 'faster':
        settings.faster();
        return speaker.say(t('webTalkFaster'), 'user');
      case 'slower':
        settings.slower();
        return speaker.say(t('webTalkSlower'), 'user');
      case 'help':
        return speaker.say(t('webVoiceHelp'), 'user');
      case 'reminder': {
        pending = { kind: 'add', p: a.reminder };
        const w = timeWords(a.reminder.hour, a.reminder.minute);
        return speaker.say(t('voiceConfirmation', {
          name: a.reminder.name, time: w.time, period: w.period,
          repeat: t(a.reminder.repeat === 'daily' ? 'voiceDaily' : 'voiceOnce'),
        }) + ' ' + t('webTapToTalk'), 'user');
      }
      case 'reminder_needs_period':
        return speaker.say(t('webReminderNeedPeriod', { name: a.name }), 'user');
      case 'delete': {
        const r = store.findByName(a.name)[0];
        if (!r) return speaker.say(t('webTalkNotFound', { name: a.name }), 'user');
        pending = { kind: 'delete', r };
        return speaker.say(t('webTalkDeleteAsk', { name: r.name }), 'user');
      }
      case 'yes':
      case 'no':
      case 'unknown':
        return speaker.say(`${t('webTalkHeard', { text })} ${t('webVoiceHelp')}`, 'user');
    }
  }

  // ── الفلوس: شغالة لوحدها طول ما الكاميرا مفتوحة.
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
          sayMoney(out);
          if (out.some((x) => x.kind === 'unsureCloser' || x.kind === 'unsureTip')) void reviewUnsure();
        }
      }
      await new Promise((r) => setTimeout(r, config.money_frame_gap_ms));
    }
  }

  // ── القراية والوصف: صورة كاملة الجودة.
  async function withPhoto(work: (frame: HTMLCanvasElement) => Promise<void>) {
    if (busy) return speaker.say(t('webStillWorking'), 'user');
    busy = true;
    paused = true;
    try {
      const frame = await camera.photo(config.read_frame_px);
      if (!frame) return speaker.say(t('ocrNoFrame'), 'user');
      const problem = checkCanvas(frame);
      // المتغطية والضلمة مالهاش لازمة تتبعت. المهزوزة بنقول عليها ونكمّل.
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
    if (running) speaker.say(t('webSeeIntro'), 'user');
    void loop();
  })();
}

// ───────────── تذكيراتي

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
    button(t('webBack'), see, 'secondary'),
  ));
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
    button(t('webBack'), see, 'secondary'),
  ));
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
  new ReminderScheduler(store, ring).start();
  if (settings.consent === null) consentScreen(see);
  else see();
}
