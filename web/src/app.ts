// الشاشات (W02، قرار 25): الرئيسية فيها «شوف» و«اتكلم»، والكاميرا بتفتح في «شوف» بس.
import { askAi, type AiFailure } from './ai/gemini';
import { MoneyDetector } from './money/detector';
import { MoneyLogic, type MoneySpeech } from './money/logic';
import { egyptianNumber, moneyPhrase } from './money/phrases';
import { moneySettings } from './money/settings';
import type { ParsedReminder, Reminder } from './reminders/types';
import { browserStorage, Settings, type Speed } from './settings';
import { listenOnce, micSupported } from './speech/listen';
import { browserSynth, Speaker } from './speech/speaker';
import { t } from './strings';
import config from './config.json';
import {
  parseReminder,
  parseVoiceCommand,
  ReminderScheduler,
  ReminderStore,
  todayReminders,
} from './talk/reminders-adapter';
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

// ───────────── الرئيسية

function home() {
  const s = el('section', { className: 'screen' },
    el('h1', { textContent: t('webAppName'), tabIndex: -1 }),
    button(t('seeButton'), see, 'huge'),
    button(t('talkButton'), talk, 'huge'),
    el('div', { className: 'row' },
      button(t('webRemindersTitle'), remindersScreen, 'secondary'),
      button(t('webSettings'), settingsScreen, 'secondary'),
    ),
    message,
  );
  show(s);
  message.textContent = t('webHomeHint');
}

// ───────────── «شوف»: الفلوس + معايا كام؟ + اقرأ المكتوب + إيه قدامي؟

function see() {
  const camera = new Camera();
  const logic = new MoneyLogic(money);
  let running = true;
  let paused = false;
  let checking = false;
  const clock = () => performance.now() / 1000;

  const countBtn = button(t('moneyCountButton'), () => {
    if (logic.counting) {
      speaker.say(t('moneyCountFinished', { amount: egyptianNumber(logic.endCount()) }), 'user');
    } else {
      logic.startCount();
      speaker.say(t('moneyCountStart'), 'user');
    }
    countBtn.textContent = t(logic.counting ? 'moneyCountEndButton' : 'moneyCountButton');
    resetBtn.hidden = !logic.counting;
  }, 'secondary');
  const resetBtn = button(t('moneyCountResetButton'), () => {
    logic.startCount();
    speaker.say(t('moneyCountStart'), 'user');
  }, 'secondary');
  resetBtn.hidden = true;

  const tap = button(t('seeRepeatHint'), () => sayMoney(logic.repeat(clock()), 'user'), 'tap');
  tap.style.opacity = '0';

  const s = el('section', { className: 'screen see' },
    camera.video,
    tap,
    el('div', { className: 'panel' },
      message,
      el('div', { className: 'row' }, countBtn, resetBtn),
      el('div', { className: 'row' },
        button(t('ocrReadButton'), () => void read(), 'secondary'),
        button(t('sceneButton'), () => void scene(), 'secondary'),
      ),
      button(t('stopButton'), home),
    ),
  );
  // التطبيق راح الخلفية: الكاميرا تقفل، ولما يرجع تفتح تاني وتقول إنها شغالة (11-edge-cases).
  const onVisibility = async () => {
    if (!running) return;
    if (document.hidden) {
      paused = true;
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
    camera.stop();
    speaker.stop();
  });

  function sayMoney(list: MoneySpeech[], priority: 'money' | 'user' = 'money') {
    if (list.length) speaker.say(list.map(moneyPhrase).join('. '), priority);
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
        if (dets) {
          const out = logic.update(dets, clock());
          sayMoney(out);
          if (out.some((x) => x.kind === 'unsureCloser' || x.kind === 'unsureTip')) void reviewUnsure();
        }
      }
      await new Promise((r) => setTimeout(r, config.money_frame_gap_ms));
    }
  }

  let busy = false;
  async function withFrame(work: (frame: HTMLCanvasElement) => Promise<void>) {
    if (busy) return speaker.say(t('webStillWorking'), 'user');
    const frame = camera.grab(config.read_frame_px);
    if (!frame) return speaker.say(t('ocrNoFrame'), 'user');
    const problem = checkCanvas(frame);
    if (problem) return speaker.say(t(qualityPhraseKey[problem]), 'user');
    paused = true;
    busy = true;
    try {
      await work(frame);
    } finally {
      busy = false;
      paused = false;
      logic.reset();
    }
  }

  async function read() {
    await withFrame(async (frame) => {
      if (canUseAi()) {
        speaker.say(t('webAiWorking'), 'user');
        const r = await askAi('read', toJpegBase64(frame, 0.85));
        if (!running) return;
        if (r.ok) return speaker.say(r.value ? t('ocrTranscription', { text: r.value }) : t('ocrEmpty'), 'answer');
        speaker.say(t('webAiFailedLocal'), 'answer');
      } else {
        speaker.say(t('webOcrLocalWorking'), 'user');
      }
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
    await withFrame(async (frame) => {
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
      speaker.say(t('webLoadingModel'), 'user');
      if (!(await detector.load())) return speaker.say(t('webModelFailed'), 'user');
      if (running) speaker.say(t('webModelReady'), 'user');
    }
    void loop();
  })();
}

// ───────────── «اتكلم»: أوامر وتذكيرات بالكلام أو بالكتابة

function timeWords(hour: number, minute: number) {
  const h = hour % 12 === 0 ? 12 : hour % 12;
  const time = minute === 0 ? egyptianNumber(h) : `${h}:${String(minute).padStart(2, '0')}`;
  return { time, period: t(hour >= 12 ? 'voicePm' : 'voiceAm') };
}

function talk() {
  let pending: { kind: 'add'; p: ParsedReminder } | { kind: 'delete'; r: Reminder } | null = null;
  const input = el('input', { type: 'text', placeholder: t('webTalkType'), label: t('webTalkType') });
  const yesNo = el('div', { className: 'row' },
    button(t('webTalkYes'), () => answer(true)),
    button(t('webTalkNo'), () => answer(false), 'secondary'),
  );
  yesNo.hidden = true;

  let open = true;
  let stopListening: (() => void) | null = null;
  const mic = button(t('webTalkMic'), async () => {
    if (!micSupported()) return speaker.say(t('webTalkMicUnsupported'), 'user');
    if (stopListening) return; // مستني الكلام خلاص
    speaker.stop();
    mic.textContent = t('webTalkListen');
    const l = listenOnce();
    stopListening = l.abort;
    const r = await l.result;
    stopListening = null;
    if (!open) return;
    mic.textContent = t('webTalkMic');
    if (!r.ok) {
      return speaker.say(t(r.reason === 'denied' ? 'webTalkMicDenied' : r.reason === 'unsupported' ? 'webTalkMicUnsupported' : 'webTalkNotHeard'), 'user');
    }
    handle(r.text);
  }, 'huge');

  const form = el('form', {}, el('div', { className: 'row' }, input, button(t('webTalkSend'), () => form.requestSubmit())));
  form.addEventListener('submit', (e) => {
    e.preventDefault();
    const text = input.value.trim();
    input.value = '';
    if (text) handle(text);
  });

  show(el('section', { className: 'screen' },
    el('h1', { textContent: t('talkButton'), tabIndex: -1 }),
    mic, message, yesNo, form,
    button(t('closeButton'), home, 'secondary'),
  ), () => {
    open = false;
    stopListening?.();
    speaker.stop();
  });
  message.textContent = t('webTalkHint');

  function ask(text: string) {
    yesNo.hidden = false;
    speaker.say(text, 'user');
  }

  function answer(yes: boolean) {
    yesNo.hidden = true;
    const p = pending;
    pending = null;
    if (!p || !yes) return speaker.say(t('webTalkCancelled'), 'user');
    if (p.kind === 'add') {
      store.add(p.p, new Date());
      speaker.say(t('webTalkSaved'), 'user');
    } else {
      store.remove(p.r.id);
      speaker.say(t('webTalkDeleted', { name: p.r.name }), 'user');
    }
  }

  function handle(text: string) {
    yesNo.hidden = true;
    if (pending) {
      if (/^(اه|آه|ايوه|أيوه|ايوة|أيوة|تمام|ماشي|نعم)/.test(text.trim())) return answer(true);
      if (/^(لا|لأ|لاء|مش عايز)/.test(text.trim())) return answer(false);
      pending = null;
    }
    const cmd = parseVoiceCommand(text);
    if (cmd) {
      switch (cmd.kind) {
        case 'time': {
          const now = new Date();
          const w = timeWords(now.getHours(), now.getMinutes());
          return speaker.say(t('webTalkTime', { time: `${w.time} ${w.period}` }), 'user');
        }
        case 'help':
          return speaker.say(t('webTalkHelp'), 'user');
        case 'repeat':
          return speaker.last ? speaker.repeat() : speaker.say(t('webTalkNothingToRepeat'), 'user');
        case 'faster':
          settings.faster();
          return speaker.say(t('webTalkFaster'), 'user');
        case 'slower':
          settings.slower();
          return speaker.say(t('webTalkSlower'), 'user');
        case 'today': {
          const list = todayReminders(store.list(), new Date());
          if (!list.length) return speaker.say(t('webTalkTodayNone'), 'user');
          const items = list.map((r) => t('webTalkTodayItem', { name: r.name, ...timeWords(r.hour, r.minute) }));
          return speaker.say(t('webTalkToday', { items: items.join(t('sceneSeparator') + ' ') }), 'user');
        }
        case 'delete': {
          const r = store.findByName(cmd.argument ?? '')[0];
          if (!r) return speaker.say(t('webTalkNotFound', { name: cmd.argument ?? '' }), 'user');
          pending = { kind: 'delete', r };
          return ask(t('webTalkDeleteAsk', { name: r.name }));
        }
        case 'edit':
          return speaker.say(t('webTalkEditHint', { name: cmd.argument ?? '' }), 'user');
      }
    }
    const p = parseReminder(text);
    if (p) {
      pending = { kind: 'add', p };
      const w = timeWords(p.hour, p.minute);
      return ask(t('voiceConfirmation', { name: p.name, time: w.time, period: w.period, repeat: t(p.repeat === 'daily' ? 'voiceDaily' : 'voiceOnce') }));
    }
    // نقول اللي سمعناه عشان المستخدم يعرف المايك فهم إيه.
    speaker.say(`${t('webTalkHeard', { text })} ${t('webTalkUnknown')}`, 'user');
  }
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
    button(t('webBack'), home, 'secondary'),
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
    button(t('webBack'), home, 'secondary'),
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
  if (settings.consent === null) consentScreen(home);
  else home();
}
