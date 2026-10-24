import 'money_settings.dart';

/// ورقة لقاها الموديل في لقطة: رقم الفئة (بنفس ترتيب money.json) ونسبة الثقة.
class Detection {
  const Detection(this.classIndex, this.confidence);

  final int classIndex;
  final double confidence;

  @override
  String toString() => 'Detection($classIndex, $confidence)';
}

/// التطبيق يقول إيه.
enum MoneySpeechKind {
  /// «دي X جنيه».
  value,

  /// «مش متأكد، قرّب الورقة» (الثقة بين الحدّين).
  unsureCloser,

  /// «مش متأكد» + نصيحة (الثقة بين حد الدوشة والحد الواطي).
  unsureTip,
}

class MoneySpeech {
  const MoneySpeech.value(int this.value) : kind = MoneySpeechKind.value;
  const MoneySpeech.unsureCloser() : kind = MoneySpeechKind.unsureCloser, value = null;
  const MoneySpeech.unsureTip() : kind = MoneySpeechKind.unsureTip, value = null;

  final MoneySpeechKind kind;

  /// قيمة الورقة بالجنيه (للنوع value بس).
  final int? value;

  @override
  bool operator ==(Object other) => other is MoneySpeech && other.kind == kind && other.value == value;

  @override
  int get hashCode => Object.hash(kind, value);

  @override
  String toString() => 'MoneySpeech($kind, $value)';
}

/// منطق الفلوس (docs/analysis/06-money-logic.md)، من غير كاميرا ولا موديل ولا صوت.
///
/// كل لقطة: [update] بالورق اللي الموديل لقاه، وبيرجع الجمل اللي تتقال (أو ولا حاجة).
/// - الثقة >= high: يقول الفئة **مرة واحدة** طول ما هي قدام الكاميرا (بالقيمة: العشرة الورق
///   والعشرة البلاستيك واحد، عشان لو الموديل اتلخبط بينهم على نفس الورقة مايقولهاش تاني).
///   لو اختفت أكتر من goneAfter وظهرت تاني: تتقال تاني.
/// - بين noise وhigh: «مش متأكد» بس لو فضل كده unsureHold، ومش قبل unsureRepeat من آخر مرة،
///   ومش وفيه ورقة لسه متقال عليها رقم.
/// - تحت noise، والفئات اللي value بتاعتها null (not_egp): بتتجاهل.
class MoneyLogic {
  MoneyLogic(this.settings);

  final MoneySettings settings;

  /// القيم (بالجنيه) اللي اتقالت ولسه قدام الكاميرا.
  final Set<int> _announced = {};

  /// آخر مرة كل قيمة ظهرت فيها (فوق حد الدوشة).
  final Map<int, Duration> _lastSeen = {};

  /// من إمتى وهو مش متأكد من غير انقطاع.
  Duration? _unsureSince;

  /// آخر مرة قال «مش متأكد».
  Duration? _lastUnsure;

  /// [now]: الوقت من أي نقطة ثابتة (زي ساعة إيقاف)، عشان الاختبارات تتحكم فيه.
  List<MoneySpeech> update(List<Detection> detections, Duration now) {
    // 1. أعلى ثقة لكل قيمة، من غير الفئات المتجاهلة واللي تحت حد الدوشة.
    final best = <int, double>{};
    for (final d in detections) {
      if (d.classIndex < 0 || d.classIndex >= settings.classes.length) continue;
      final value = settings.classes[d.classIndex].value;
      if (value == null) continue;
      if (d.confidence < settings.noise) continue;
      if (d.confidence > (best[value] ?? -1)) best[value] = d.confidence;
    }

    // 2. الورق اللي اتقال واختفى أكتر من goneAfter: ننساه (قبل ما نحدّث آخر ظهور).
    _announced.removeWhere((c) => now - _lastSeen[c]! > settings.goneAfter);
    for (final value in best.keys) {
      _lastSeen[value] = now;
    }

    // 3. الورق الواثقين منه ولسه ماتقالش.
    final speech = <MoneySpeech>[];
    best.forEach((value, confidence) {
      if (confidence >= settings.high && _announced.add(value)) {
        speech.add(MoneySpeech.value(value));
      }
    });
    if (speech.isNotEmpty) {
      _unsureSince = null;
      return speech;
    }

    // 4. «مش متأكد»: ورق مش واثقين منه، ومفيش ورقة متقال عليها رقم قدام الكاميرا.
    final unsure = [
      for (final e in best.entries)
        if (!_announced.contains(e.key)) e.value,
    ];
    if (unsure.isEmpty || _announced.isNotEmpty) {
      _unsureSince = null;
      return speech;
    }
    final since = _unsureSince ??= now;
    if (now - since < settings.unsureHold) return speech;
    final last = _lastUnsure;
    if (last != null && now - last < settings.unsureRepeat) return speech;
    _lastUnsure = now;
    final top = unsure.reduce((a, b) => a > b ? a : b);
    speech.add(top >= settings.low ? const MoneySpeech.unsureCloser() : const MoneySpeech.unsureTip());
    return speech;
  }

  /// الكاميرا وقفت (التطبيق راح الخلفية): نبدأ من الأول لما ترجع.
  void reset() {
    _announced.clear();
    _lastSeen.clear();
    _unsureSince = null;
    _lastUnsure = null;
  }
}
