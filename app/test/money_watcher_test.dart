// الربط: لقطة ← موديل وهمي ← منطق الفلوس ← صوت وهمي.
import 'dart:async';

import 'package:ain/l10n/app_localizations_ar.dart';
import 'package:ain/money/money_logic.dart';
import 'package:ain/money/money_watcher.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  final s = AppStringsAr();
  late FakeDetector detector;
  late FakeSpeaker speaker;
  late MoneyWatcher watcher;
  var now = Duration.zero;

  Future<void> make({bool loads = true, bool voice = true, bool gpuWorks = true}) async {
    detector = FakeDetector(loads: loads, gpuWorks: gpuWorks);
    speaker = FakeSpeaker(available: voice)..advanceClock = (d) => now += d;
    now = Duration.zero;
    watcher = MoneyWatcher(
      detector: detector,
      logic: MoneyLogic(realSettings()),
      speaker: speaker,
      strings: s,
      clock: () => now,
      showDiagnostics: true,
    );
    await watcher.start();
  }

  tearDown(() => watcher.dispose());

  /// [n] لقطات كل 200 مللي.
  Future<void> frames(int n) async {
    for (var i = 0; i < n; i++) {
      now += const Duration(milliseconds: 200);
      await watcher.onFrame(blankFrame());
    }
  }

  test('ورقة خمسين واثق منها: بيقول «دي خمسين جنيه» مرة واحدة', () async {
    await make();
    detector.next = const [Detection(3, 0.95)];
    for (var i = 0; i < 5; i++) {
      now += const Duration(milliseconds: 200);
      await watcher.onFrame(blankFrame());
    }
    expect(speaker.said, [s.money50]);
    expect(watcher.lastPhrase, s.money50);
  });

  test('لقطة جت والموديل لسه شغال: بتتساب', () async {
    await make();
    detector.detectGate = Completer<void>();
    final first = watcher.onFrame(blankFrame());
    await watcher.onFrame(blankFrame());
    await watcher.onFrame(blankFrame());
    expect(detector.detectCalls, 1);
    detector.detectGate!.complete();
    await first;
  });

  test('التطبيق راح الخلفية والموديل شغال: النتيجة القديمة ماتتقالش', () async {
    await make();
    detector.next = const [Detection(3, 0.95)];
    detector.detectGate = Completer<void>();
    final pending = watcher.onFrame(blankFrame());
    watcher.pause();
    detector.detectGate!.complete();
    await pending;
    expect(speaker.said, isEmpty);
    expect(speaker.stopCalls, greaterThan(0));
  });

  test('بعد الرجوع من الخلفية: نفس الورقة بتتقال تاني', () async {
    await make();
    detector.next = const [Detection(3, 0.95)];
    await frames(3);
    watcher.pause();
    await watcher.onFrame(blankFrame()); // واقف: مابيشتغلش
    watcher.resume();
    await frames(3);
    expect(speaker.said, [s.money50, s.money50]);
  });

  test('الموديل مااشتغلش: بيقول كده، ومابيشغّلش الموديل على اللقطات', () async {
    await make(loads: false);
    expect(watcher.modelFailed, isTrue);
    expect(speaker.said, [s.moneyModelFailed]);
    await watcher.onFrame(blankFrame());
    expect(detector.detectCalls, 0);
  });

  test('مفيش صوت عربي: voiceAvailable = false، والجملة بتتسجل للشاشة', () async {
    await make(voice: false);
    expect(watcher.voiceAvailable, isFalse);
    detector.next = const [Detection(1, 0.95)];
    await frames(3);
    expect(watcher.lastPhrase, s.money10);
  });

  test('القفل والموديل شغال: الموديل بيتقفل بعد ما يخلص بس', () async {
    await make();
    detector.detectGate = Completer<void>();
    final pending = watcher.onFrame(blankFrame());
    watcher.dispose();
    expect(detector.closeCalls, 0);
    detector.detectGate!.complete();
    await pending;
    expect(detector.closeCalls, 1);
    // tearDown بيقفل تاني: نعمل واحد جديد عشان مايتقفلش مرتين.
    await make();
  });

  test('ورقتين بعشرين: جملة واحدة بالعدد والمجموع', () async {
    await make();
    detector.next = const [Detection(2, 0.95, Box(0.05, 0.3, 0.3, 0.7)), Detection(2, 0.95, Box(0.6, 0.3, 0.85, 0.7))];
    await frames(6);
    expect(speaker.said, ['قدامك ورقتين بعشرين، مجموعهم أربعين جنيه']);
  });

  test('التشخيص: وقت التجهيز والموديل والمنطق والصوت، والورق، وسبب السكوت', () async {
    await make();
    final d = watcher.diagnostics;
    var changes = 0;
    d.addListener(() => changes++);
    detector.next = const [Detection(3, 0.95)];
    await frames(2);
    expect(d.prepare, const Duration(milliseconds: 40));
    expect(d.model, const Duration(milliseconds: 120));
    expect(d.frameGap, const Duration(milliseconds: 200));
    expect(d.quiet, MoneyQuiet.collecting);
    expect(d.bills.single.frames, 2);
    expect(d.speech, isNull);
    await frames(1);
    expect(d.quiet, MoneyQuiet.spoke);
    expect(d.speech, isNotNull);
    expect(changes, 4); // 3 لقطات + الصوت بدأ
  });

  test('من غير شاشة التشخيص: مابيبلّغش عن كل لقطة', () async {
    detector = FakeDetector();
    speaker = FakeSpeaker();
    watcher = MoneyWatcher(
      detector: detector,
      logic: MoneyLogic(realSettings()),
      speaker: speaker,
      strings: s,
      clock: () => now,
      showDiagnostics: false,
    );
    await watcher.start();
    var changes = 0;
    watcher.diagnostics.addListener(() => changes++);
    await frames(3);
    expect(changes, 0);
  });

  test('الضغطة: بيسكت اللي بيتقال ويعيد النتيجة على طول', () async {
    await make();
    detector.next = const [Detection(3, 0.95)];
    await frames(3);
    final stops = speaker.stopCalls;
    await watcher.repeat();
    expect(speaker.stopCalls, stops + 1);
    expect(speaker.said, [s.money50, s.money50]);
  });

  test('الضغطة ومفيش ورق: «مش شايف فلوس قدامي»', () async {
    await make();
    await watcher.repeat();
    expect(speaker.said, [s.moneyNothing]);
  });

  test('الضغطة والموديل مااشتغلش: مابيقولش حاجة زيادة', () async {
    await make(loads: false);
    await watcher.repeat();
    expect(speaker.said, [s.moneyModelFailed]);
  });

  test('بيبدأ بالـ CPU (اللي في money.json)، وزرار التشخيص بيجرّب GPU ويرجع', () async {
    await make();
    expect(detector.loadRequests, [null]);
    expect(watcher.diagnostics.usingGpu, isFalse);
    await watcher.switchBackend();
    expect(detector.loadRequests.last, isTrue);
    expect(watcher.diagnostics.usingGpu, isTrue);
    await watcher.switchBackend();
    expect(detector.loadRequests.last, isFalse);
    expect(watcher.diagnostics.usingGpu, isFalse);
  });

  test('الـ GPU فشل: بيرجع CPU ويقول في التشخيص، والفلوس شغالة', () async {
    await make(gpuWorks: false);
    await watcher.switchBackend();
    expect(watcher.diagnostics.usingGpu, isFalse);
    expect(watcher.diagnostics.gpuFailed, isTrue);
    expect(watcher.modelFailed, isFalse);
    detector.next = const [Detection(3, 0.95)];
    await frames(3);
    expect(speaker.said, [s.money50]);
  });

  test('التبديل بيستنى اللقطة اللي شغالة تخلص', () async {
    await make();
    detector.detectGate = Completer<void>();
    final pending = watcher.onFrame(blankFrame());
    final switching = watcher.switchBackend();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(detector.loadRequests, [null]);
    detector.detectGate!.complete();
    await pending;
    await switching;
    expect(detector.loadRequests, [null, true]);
  });

  test('الموديل وقع ومارجعش (الـ GPU فشل والـ CPU كمان): بيقول إن الموديل مااشتغلش بدل ما يسكت', () async {
    await make();
    detector.isLoaded = false;
    await watcher.onFrame(blankFrame());
    expect(watcher.modelFailed, isTrue);
    expect(speaker.said, [s.moneyModelFailed]);
    await watcher.onFrame(blankFrame());
    expect(detector.detectCalls, 1);
  });

  test('وقت الصوت: من ساعة ما الجملة اتطلبت لحد ما الصوت بدأ فعلًا', () async {
    await make();
    detector.next = const [Detection(3, 0.95)];
    speaker.startDelay = const Duration(milliseconds: 300);
    await frames(3);
    expect(watcher.diagnostics.speech, const Duration(milliseconds: 300));
  });
}
