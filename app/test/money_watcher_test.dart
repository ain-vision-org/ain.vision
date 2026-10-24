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

  Future<void> make({bool loads = true, bool voice = true}) async {
    detector = FakeDetector(loads: loads);
    speaker = FakeSpeaker(available: voice);
    now = Duration.zero;
    watcher = MoneyWatcher(
      detector: detector,
      logic: MoneyLogic(realSettings()),
      speaker: speaker,
      strings: s,
      clock: () => now,
    );
    await watcher.start();
  }

  tearDown(() => watcher.dispose());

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
    await watcher.onFrame(blankFrame());
    watcher.pause();
    await watcher.onFrame(blankFrame()); // واقف: مابيشتغلش
    watcher.resume();
    now += const Duration(milliseconds: 200);
    await watcher.onFrame(blankFrame());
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
    await watcher.onFrame(blankFrame());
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
}
