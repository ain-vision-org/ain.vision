import 'package:flutter/foundation.dart';

import '../camera/camera_frame.dart';
import '../l10n/app_localizations.dart';
import '../speech/speaker.dart';
import 'money_detector.dart';
import 'money_logic.dart';

/// الجملة اللي بتتقال لكل نتيجة من منطق الفلوس (من ملف الجمل).
String moneyPhrase(AppStrings s, MoneySpeech speech) {
  switch (speech.kind) {
    case MoneySpeechKind.unsureCloser:
      return s.moneyUnsureCloser;
    case MoneySpeechKind.unsureTip:
      return s.moneyUnsureTip;
    case MoneySpeechKind.value:
      return switch (speech.value) {
        5 => s.money5,
        10 => s.money10,
        20 => s.money20,
        50 => s.money50,
        100 => s.money100,
        200 => s.money200,
        _ => throw ArgumentError('مفيش جملة للفئة ${speech.value}'),
      };
  }
}

/// بيربط: لقطة الكاميرا ← الموديل ← منطق الفلوس ← الصوت.
/// لقطة واحدة بس في كل مرة: اللقطات اللي بتيجي والموديل شغال بتتساب.
class MoneyWatcher extends ChangeNotifier {
  MoneyWatcher({
    required this.detector,
    required this.logic,
    required this.speaker,
    required this.strings,
    Duration Function()? clock,
  }) : _clock = clock ?? _stopwatchClock();

  final MoneyDetector detector;
  final MoneyLogic logic;
  final Speaker speaker;
  final AppStrings strings;
  final Duration Function() _clock;

  static Duration Function() _stopwatchClock() {
    final watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  bool _ready = false;
  bool _busy = false;
  bool _paused = false;
  bool _disposed = false;

  /// الموديل مااشتغلش.
  bool get modelFailed => _modelFailed;
  bool _modelFailed = false;

  /// null لحد ما نعرف. false = مفيش صوت عربي، فالجمل بتظهر على الشاشة.
  bool? get voiceAvailable => _voiceAvailable;
  bool? _voiceAvailable;

  /// آخر جملة اتقالت (بتظهر على الشاشة لو مفيش صوت عربي).
  String? get lastPhrase => _lastPhrase;
  String? _lastPhrase;

  /// بيحمّل الموديل والصوت. مرة واحدة أول ما الشاشة تفتح.
  Future<void> start() async {
    final results = await Future.wait([detector.load(), speaker.init()]);
    if (_disposed) {
      detector.close();
      return;
    }
    _modelFailed = !results[0];
    _voiceAvailable = results[1];
    _ready = !_modelFailed;
    notifyListeners();
    if (_modelFailed) await speaker.say(strings.moneyModelFailed);
  }

  /// كل لقطة من الكاميرا بتيجي هنا.
  Future<void> onFrame(CameraFrame frame) async {
    if (!_ready || _busy || _paused || _disposed) return;
    _busy = true;
    try {
      final detections = await detector.detect(frame);
      // لو التطبيق راح الخلفية والموديل شغال: النتيجة دي قديمة.
      if (_paused || _disposed) return;
      for (final speech in logic.update(detections, _clock())) {
        final text = moneyPhrase(strings, speech);
        _lastPhrase = text;
        notifyListeners();
        await speaker.say(text);
      }
    } catch (_) {
      // لقطة باظت: نكمّل باللي بعدها.
    } finally {
      _busy = false;
      if (_disposed) detector.close();
    }
  }

  /// التطبيق راح الخلفية: نسكت ونبدأ من الأول لما يرجع.
  void pause() {
    _paused = true;
    logic.reset();
    speaker.stop();
  }

  void resume() => _paused = false;

  @override
  void dispose() {
    _disposed = true;
    if (!_busy) detector.close();
    speaker.stop();
    super.dispose();
  }
}
