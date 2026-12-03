import 'package:flutter/foundation.dart';

import '../camera/camera_frame.dart';
import '../l10n/app_localizations.dart';
import '../speech/speaker.dart';
import 'money_detector.dart';
import 'money_logic.dart';
import 'money_phrases.dart';

export 'money_phrases.dart' show moneyPhrase;

/// أرقام شاشة التشخيص (قرار 29). **في الذاكرة بس**: مابتتحفظش ومابتتكتبش في السجل.
class MoneyDiagnostics extends ChangeNotifier {
  /// الورق زي ما المنطق شايفه في آخر لقطة.
  List<BillView> bills = const [];

  /// ليه ساكت في آخر لقطة.
  MoneyQuiet quiet = MoneyQuiet.noBills;

  /// تجهيز اللقطة، والموديل، والمنطق في آخر لقطة.
  Duration prepare = Duration.zero;
  Duration model = Duration.zero;
  Duration logic = Duration.zero;

  /// آخر جملة: من ساعة ما طلبناها لحد ما الصوت بدأ فعلًا (فيه الاستنى ورا الجملة اللي قبلها).
  Duration? speech;

  /// الوقت بين آخر لقطتين اتحللوا.
  Duration? frameGap;

  bool usingGpu = false;
  bool gpuFailed = false;

  /// بيتغيّر وإحنا بنبدّل CPU وGPU.
  bool switching = false;

  void changed() => notifyListeners();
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
    bool? showDiagnostics,
  }) : _clock = clock ?? _stopwatchClock(),
       showDiagnostics = showDiagnostics ?? kDebugMode;

  final MoneyDetector detector;
  final MoneyLogic logic;
  final Speaker speaker;
  final AppStrings strings;
  final Duration Function() _clock;

  /// شاشة التشخيص فوق الكاميرا: في نسخة الـ debug بس (قرار 29).
  final bool showDiagnostics;

  final MoneyDiagnostics diagnostics = MoneyDiagnostics();

  static Duration Function() _stopwatchClock() {
    final watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  bool _ready = false;
  bool _busy = false;
  bool _paused = false;
  bool _disposed = false;
  Duration? _lastFrameAt;
  int _frameGeneration = 0;

  /// الموديل مااشتغلش.
  bool get modelFailed => _modelFailed;
  bool _modelFailed = false;

  /// null لحد ما نعرف. false = مفيش صوت عربي، فالجمل بتظهر على الشاشة.
  bool? get voiceAvailable => _voiceAvailable;
  bool? _voiceAvailable;

  /// آخر جملة اتقالت (بتظهر على الشاشة لو مفيش صوت عربي).
  String? get lastPhrase => _lastPhrase;
  String? _lastPhrase;

  bool get counting => logic.counting;
  bool get canCount => _ready;

  Future<void> toggleCount() async {
    if (!_ready || _paused || _disposed) return;
    _frameGeneration++;
    if (logic.counting) {
      final total = logic.endCount();
      await _announceCount(strings.moneyCountFinished(egyptianNumber(strings, total)));
    } else {
      logic.startCount();
      await _announceCount(strings.moneyCountStart);
    }
  }

  Future<void> resetCount() async {
    if (!_ready || _paused || _disposed || !logic.counting) return;
    _frameGeneration++;
    logic.startCount();
    await _announceCount(strings.moneyCountStart);
  }

  void endCount() {
    if (logic.counting) logic.endCount();
  }

  Future<void> _announceCount(String text) async {
    final generation = _frameGeneration;
    _lastPhrase = text;
    notifyListeners();
    await speaker.stop();
    if (!_disposed && !_paused && generation == _frameGeneration) await speaker.say(text);
  }

  /// بيحمّل الموديل والصوت. مرة واحدة أول ما الشاشة تفتح.
  Future<void> start() async {
    speaker.onStart = _onSpeechStart;
    final results = await Future.wait([detector.load(), speaker.init()]);
    if (_disposed) {
      detector.close();
      return;
    }
    _modelFailed = !results[0];
    _voiceAvailable = results[1];
    _ready = !_modelFailed;
    _updateBackend();
    notifyListeners();
    if (_modelFailed) await speaker.say(strings.moneyModelFailed);
  }

  /// كل لقطة من الكاميرا بتيجي هنا.
  Future<void> onFrame(CameraFrame frame) async {
    if (!_ready || _busy || _paused || _disposed) return;
    _busy = true;
    final generation = _frameGeneration;
    try {
      final result = await detector.detect(frame);
      // لو التطبيق راح الخلفية والموديل شغال: النتيجة دي قديمة.
      if (_paused || _disposed || generation != _frameGeneration) return;
      // الموديل وقع ومارجعش (الـ GPU فشل والـ CPU كمان): نقول بدل ما نسكت.
      if (!detector.isLoaded) {
        _ready = false;
        _modelFailed = true;
        notifyListeners();
        await speaker.say(strings.moneyModelFailed);
        return;
      }
      final now = _clock();
      final logicWatch = Stopwatch()..start();
      final speech = logic.update(result.detections, now);
      logicWatch.stop();
      final d = diagnostics
        ..prepare = result.prepare
        ..model = result.model
        ..logic = logicWatch.elapsed
        ..frameGap = _lastFrameAt == null ? null : now - _lastFrameAt!
        ..bills = logic.bills
        ..quiet = logic.quiet;
      _lastFrameAt = now;
      _updateBackend();
      await _say(speech, generation);
      if (showDiagnostics && !_disposed) d.changed();
    } catch (_) {
      // لقطة باظت: نكمّل باللي بعدها.
    } finally {
      _busy = false;
      if (_disposed) detector.close();
    }
  }

  /// الضغطة على «شوف»: يعيد النتيجة الحالية على طول (بدل «كرّر» لحد T23، قرار 28).
  Future<void> repeat() async {
    if (!_ready || _paused || _disposed) return;
    final generation = _frameGeneration;
    await speaker.stop();
    if (_disposed || _paused || generation != _frameGeneration) return;
    await _say(logic.repeat(_clock()), generation);
    if (showDiagnostics && !_disposed) {
      diagnostics
        ..quiet = logic.quiet
        ..changed();
    }
  }

  /// شاشة التشخيص: يبدّل بين CPU وGPU عشان نقارن الوقت على الموبايل (قرار 30).
  Future<void> switchBackend() async {
    if (!_ready || _disposed || diagnostics.switching) return;
    final wantGpu = !detector.usingGpu;
    diagnostics
      ..switching = true
      ..changed();
    _ready = false;
    // نستنى اللقطة اللي شغالة تخلص قبل ما نقفل الموديل.
    while (_busy) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    if (_disposed) return;
    var ok = await detector.load(gpu: wantGpu);
    if (!ok) ok = await detector.load(gpu: false);
    if (_disposed) {
      detector.close();
      return;
    }
    _modelFailed = !ok;
    _ready = ok;
    diagnostics.switching = false;
    _updateBackend();
    diagnostics.changed();
    notifyListeners();
  }

  Future<void> _say(List<MoneySpeech> speech, int generation) async {
    for (final s in speech) {
      if (_disposed || _paused || generation != _frameGeneration) return;
      final text = moneyPhrase(strings, s);
      _lastPhrase = text;
      notifyListeners();
      _speechAskedAt = _clock();
      await speaker.say(text);
    }
  }

  Duration? _speechAskedAt;

  void _onSpeechStart() {
    final asked = _speechAskedAt;
    if (asked == null || _disposed) return;
    _speechAskedAt = null;
    diagnostics.speech = _clock() - asked;
    if (showDiagnostics) diagnostics.changed();
  }

  void _updateBackend() {
    diagnostics
      ..usingGpu = detector.usingGpu
      ..gpuFailed = detector.gpuFailed;
  }

  /// التطبيق راح الخلفية: نسكت ونبدأ من الأول لما يرجع.
  void pause() {
    _paused = true;
    _frameGeneration++;
    _lastFrameAt = null;
    logic.reset();
    speaker.stop();
  }

  void resume() => _paused = false;

  @override
  void dispose() {
    _disposed = true;
    speaker.onStart = null;
    if (!_busy) detector.close();
    speaker.stop();
    diagnostics.dispose();
    super.dispose();
  }
}
