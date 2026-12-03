import 'dart:math' as math;

import 'money_settings.dart';

/// مربع في اللقطة **المعدولة**، من 0 لـ 1 (0 = الشمال أو فوق).
class Box {
  const Box(this.left, this.top, this.right, this.bottom);

  /// اللقطة كلها (للنتايج الوهمية اللي مالهاش مكان).
  static const whole = Box(0, 0, 1, 1);

  final double left, top, right, bottom;

  double get width => math.max(0, right - left);
  double get height => math.max(0, bottom - top);
  double get area => width * height;
  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;

  bool contains(double x, double y) => x >= left && x <= right && y >= top && y <= bottom;

  /// التداخل: المساحة المشتركة ÷ المساحة كلها.
  double iou(Box o) {
    final w = math.min(right, o.right) - math.max(left, o.left);
    final h = math.min(bottom, o.bottom) - math.max(top, o.top);
    if (w <= 0 || h <= 0) return 0;
    final inter = w * h;
    final union = area + o.area - inter;
    return union <= 0 ? 0 : inter / union;
  }

  @override
  String toString() => 'Box($left, $top, $right, $bottom)';
}

/// ورقة لقاها الموديل في لقطة: رقم الفئة (بنفس ترتيب money.json) ونسبة الثقة ومكانها.
class Detection {
  const Detection(this.classIndex, this.confidence, [this.box = Box.whole]);

  final int classIndex;
  final double confidence;
  final Box box;

  @override
  String toString() => 'Detection($classIndex, $confidence, $box)';
}

/// التطبيق يقول إيه.
enum MoneySpeechKind {
  count,
  countReady,
  /// اللي قدامه دلوقتي: «دي خمسين جنيه»، أو «قدامك ورقتين بعشرين، مجموعهم أربعين جنيه».
  scene,

  /// «مش متأكد، قرّب الورقة» (المتوسط بين الحدّين).
  unsureCloser,

  /// «مش متأكد» + نصيحة (المتوسط تحت الحد الواطي).
  unsureTip,

  /// «مش شايف فلوس قدامي» (الضغطة على الشاشة ومفيش ورق).
  nothing,
}

class MoneySpeech {
  /// [values]: قيمة كل ورقة واثق منها قدام الكاميرا، من الأكبر للأصغر.
  const MoneySpeech.scene(this.values) : kind = MoneySpeechKind.scene, otherBill = false, sessionTotal = null;
  const MoneySpeech.unsureCloser({this.otherBill = false}) : kind = MoneySpeechKind.unsureCloser, values = const [], sessionTotal = null;
  const MoneySpeech.unsureTip({this.otherBill = false}) : kind = MoneySpeechKind.unsureTip, values = const [], sessionTotal = null;
  const MoneySpeech.nothing() : kind = MoneySpeechKind.nothing, values = const [], otherBill = false, sessionTotal = null;
  const MoneySpeech.count(this.sessionTotal, [this.values = const []]) : kind = MoneySpeechKind.count, otherBill = false;
  const MoneySpeech.countReady() : kind = MoneySpeechKind.countReady, values = const [], otherBill = false, sessionTotal = null;

  /// ورقة واحدة: «دي X جنيه».
  factory MoneySpeech.value(int value) => MoneySpeech.scene([value]);

  final MoneySpeechKind kind;
  final List<int> values;
  final int? sessionTotal;

  /// «مش متأكد» على ورقة، وفيه ورقة تانية واثق منها قدام الكاميرا.
  final bool otherBill;

  int get total => values.fold(0, (a, b) => a + b);

  @override
  bool operator ==(Object other) =>
      other is MoneySpeech &&
      other.kind == kind &&
      other.otherBill == otherBill &&
      other.sessionTotal == sessionTotal &&
      other.values.length == values.length &&
      [for (var i = 0; i < values.length; i++) other.values[i] == values[i]].every((same) => same);

  @override
  int get hashCode => Object.hash(kind, otherBill, sessionTotal, Object.hashAll(values));

  @override
  String toString() => 'MoneySpeech($kind, $values${otherBill ? ', other' : ''})';
}

/// ليه التطبيق ساكت في آخر لقطة (لشاشة التشخيص).
enum MoneyQuiet {
  /// اتكلم.
  spoke,

  /// مفيش ورق فوق حد الدوشة.
  noBills,

  /// الموديل شايفها مش فلوس مصرية (not_egp).
  notMoney,

  /// لسه بيجمّع لقطات للحكم.
  collecting,

  /// مستني ورق تاني لسه بيتجمّعله لقطات.
  settling,

  /// الورق اتقال ومفيش تغيير.
  alreadySaid,

  /// نفس المشهد اتقال من شوية.
  cooldown,

  /// مش واثق، ومستني يفضل كده شوية قبل «مش متأكد».
  unsureHold,

  /// «مش متأكد» اتقالت من شوية.
  unsureRepeat,
}

/// حالة كل ورقة (لشاشة التشخيص).
enum BillState { collecting, confident, unsure, notMoney }

/// ورقة زي ما المنطق شايفها دلوقتي (لشاشة التشخيص بس).
class BillView {
  const BillView({
    required this.id,
    required this.box,
    required this.seenNow,
    required this.classIndex,
    required this.confidence,
    required this.average,
    required this.frames,
    required this.state,
    required this.saidValue,
  });

  final int id;
  final Box box;
  final bool seenNow;

  /// الفئة والثقة في آخر لقطة اتشافت فيها.
  final int classIndex;
  final double confidence;

  /// أعلى متوسط (null لحد ما اللقطات تكمل).
  final double? average;

  /// عدد اللقطات اللي اتجمعت للحكم.
  final int frames;
  final BillState state;

  /// القيمة اللي اتقالت للورقة دي (null لو لسه).
  final int? saidValue;
}

/// منطق الفلوس في «شوف» (docs/analysis/06-money-logic.md جزء 9.1)، من غير كاميرا ولا موديل ولا صوت.
///
/// كل لقطة: [update] بالورق اللي الموديل لقاه، وبيرجع الجمل اللي تتقال (أو ولا حاجة).
/// - كل ورقة بتتتابع لوحدها بمكانها، والحكم من متوسط آخر averageFrames لقطة ليها.
/// - المشهد كله في جملة واحدة لما يتغيّر فعلًا (ورقة جديدة، قيمة اتغيّرت، ورقة اتقدّمت تاني)،
///   ونفس المشهد مايتقالش تاني قبل repeatCooldown.
/// - «مش متأكد» لكل ورقة مش واثق منها، حتى لو فيه ورقة تانية اتقالت.
class MoneyLogic {
  MoneyLogic(this.settings);

  final MoneySettings settings;

  final List<_Bill> _bills = [];
  int _nextId = 1;
  int? _countTotal;
  bool _presentationCounted = false;
  Duration? _emptySince;
  int _emptyFrames = 0;

  bool get counting => _countTotal != null;

  void startCount() {
    _countTotal = 0;
    _presentationCounted = false;
    reset();
  }

  int endCount() {
    final total = _countTotal ?? 0;
    _countTotal = null;
    _presentationCounted = false;
    reset();
    return total;
  }

  /// من إمتى فيه تغيير في المشهد مستني يتقال.
  Duration? _pendingSince;

  /// آخر مشهد اتقال وإمتى.
  List<int>? _lastValues;
  Duration? _lastSpoke;

  /// آخر مرة قال «مش متأكد».
  Duration? _lastUnsure;

  /// ليه ساكت في آخر لقطة.
  MoneyQuiet get quiet => _quiet;
  MoneyQuiet _quiet = MoneyQuiet.noBills;

  /// الورق اللي المنطق متابعه دلوقتي (لشاشة التشخيص).
  List<BillView> get bills => [for (final b in _bills) b.view(settings)];

  /// [now]: الوقت من أي نقطة ثابتة (زي ساعة إيقاف)، عشان الاختبارات تتحكم فيه.
  List<MoneySpeech> update(List<Detection> detections, Duration now) {
    // 1. الورق اللي يتحسب: فئة موجودة وفوق حد الدوشة.
    final found = [
      for (final d in detections)
        if (d.classIndex >= 0 && d.classIndex < settings.classes.length && d.confidence >= settings.noise) d,
    ];

    // 2. كل مربع بالورقة اللي كانت في نفس المكان (الأقرب الأول، ورقة لكل مربع).
    final pairs = <(double, _Bill, int)>[];
    for (final b in _bills) {
      for (var i = 0; i < found.length; i++) {
        final box = found[i].box;
        final iou = b.box.iou(box);
        if (iou >= settings.matchIou || b.box.contains(box.centerX, box.centerY)) pairs.add((iou, b, i));
      }
    }
    pairs.sort((p, q) => q.$1.compareTo(p.$1));
    final usedBills = <_Bill>{};
    final usedDetections = <int>{};
    for (final b in _bills) {
      b.seenNow = false;
    }
    for (final (_, bill, i) in pairs) {
      if (usedBills.contains(bill) || usedDetections.contains(i)) continue;
      usedBills.add(bill);
      usedDetections.add(i);
      _see(bill, found[i], now);
    }
    for (var i = 0; i < found.length; i++) {
      if (usedDetections.contains(i)) continue;
      final bill = _Bill(_nextId++, found[i].box);
      _bills.add(bill);
      _see(bill, found[i], now);
    }

    for (final b in _bills) {
      if (!b.seenNow) b.missed++;
    }

    // 3. الورق اللي مااتشافش gone_after: يتنسى.
    _bills.removeWhere((b) => now - b.lastSeen > settings.goneAfter);

    // 4. الحكم على كل ورقة.
    for (final b in _bills) {
      if (!b.seenNow) {
        b.unsureSince = null;
        continue;
      }
      _judge(b, now);
    }

    if (!counting) return _speak(now);
    final group = _countPresentation(now, hasNotes: found.isNotEmpty);
    return [
      ?group,
      for (final speech in _speak(now))
        if (speech.kind != MoneySpeechKind.scene) speech,
    ];
  }

  MoneySpeech? _countPresentation(Duration now, {required bool hasNotes}) {
    if (_presentationCounted) {
      if (hasNotes) {
        _emptySince = null;
        _emptyFrames = 0;
      } else {
        _emptySince ??= now;
        _emptyFrames++;
        if (_emptyFrames >= settings.averageFrames && now - _emptySince! >= settings.goneAfter) {
          reset();
          _presentationCounted = false;
          return const MoneySpeech.countReady();
        }
      }
      return null;
    }

    final values = [
      for (final bill in _bills)
        if (bill.seenNow && !bill.fresh) ?bill.saidValue,
    ]..sort((a, b) => b.compareTo(a));
    if (values.isEmpty) return null;
    final pending = _pendingSince;
    if (pending != null && now - pending < settings.sceneSettle &&
        _bills.any((bill) => bill.collecting(settings))) {
      return null;
    }
    final total = values.fold(_countTotal!, (sum, value) => sum + value);
    _countTotal = total;
    _presentationCounted = true;
    return MoneySpeech.count(total, values);
  }

  /// الضغطة على الشاشة: النتيجة الحالية على طول، من غير مهلة.
  List<MoneySpeech> repeat(Duration now) {
    if (counting) return [MoneySpeech.count(_countTotal)];
    final values = _sceneValues();
    final unsure = _unsureBills(held: false, now: now);
    final speech = <MoneySpeech>[
      if (values.isNotEmpty) MoneySpeech.scene(values),
      if (unsure.isNotEmpty) _unsureSpeech(unsure, otherBill: values.isNotEmpty),
    ];
    if (values.isNotEmpty) {
      _lastValues = values;
      _lastSpoke = now;
      _pendingSince = null;
    }
    if (unsure.isNotEmpty) _lastUnsure = now;
    if (speech.isEmpty) speech.add(const MoneySpeech.nothing());
    _quiet = MoneyQuiet.spoke;
    return speech;
  }

  /// الكاميرا وقفت (التطبيق راح الخلفية أو ساب «شوف»): نبدأ من الأول لما ترجع.
  void reset() {
    _bills.clear();
    _emptySince = null;
    _emptyFrames = 0;
    _pendingSince = null;
    _lastValues = null;
    _lastSpoke = null;
    _lastUnsure = null;
    _quiet = MoneyQuiet.noBills;
  }

  /// الورقة اتشافت في اللقطة دي.
  void _see(_Bill b, Detection d, Duration now) {
    final missed = b.missed;
    b.missed = 0;
    b.seenNow = true;
    b.lastSeen = now;
    b.lastClass = d.classIndex;
    b.lastConfidence = d.confidence;
    b.box = d.box;
    final said = b.saidValue != null;
    // اختفت كذا لقطة ورا بعض ورجعت (اتقلبت أو اتشالت): حكم جديد من لقطات جديدة.
    if (said && missed >= settings.flipMissedFrames) b.represent();
    // مربعها صغر فجأة (بتتقلب أو بتتشال): مانجمّعش لقطات لحد ما ترجع لحجمها.
    if (said && b.refArea > 0 && d.box.area < settings.flipAreaRatio * b.refArea) {
      b.represent();
      if (++b.shrunkFrames <= settings.averageFrames) return;
      b.refArea = d.box.area; // فضلت صغيرة: ده حجمها الجديد (اتبعدت).
    }
    b.shrunkFrames = 0;
    b.window.add(_Look(settings.classes[d.classIndex].value, d.confidence));
    if (b.window.length > settings.averageFrames) b.window.removeAt(0);
    if (said && !b.fresh) b.refArea = 0.8 * b.refArea + 0.2 * d.box.area;
  }

  void _judge(_Bill b, Duration now) {
    final v = b.verdict(settings);
    if (v == null) return; // لسه بيجمّع لقطات
    if (v.value == null) {
      b.unsureSince = null; // not_egp: بتتجاهل (T11 هيقول «مش فلوس مصرية»)
      return;
    }
    if (v.average >= settings.high) {
      final changed = b.saidValue == null || b.saidValue != v.value || b.fresh;
      b.unsureSince = null;
      if (!changed) return;
      if (b.saidValue == null || b.fresh) b.refArea = b.box.area;
      b.saidValue = v.value;
      b.fresh = false;
      _pendingSince ??= now;
      return;
    }
    // مش واثق: «مش متأكد» للورقة اللي لسه ماتقالتش بس.
    if (b.saidValue == null) {
      b.unsureSince ??= now;
    }
  }

  List<MoneySpeech> _speak(Duration now) {
    final speech = <MoneySpeech>[];
    MoneyQuiet? reason;

    // المشهد اتغيّر: جملة واحدة للورق كله، بعد ما الورق اللي بيتجمّعله لقطات يخلص (أو المهلة تخلص).
    final pending = _pendingSince;
    if (pending != null) {
      final waiting = _bills.any((b) => b.collecting(settings));
      if (waiting && now - pending < settings.sceneSettle) {
        reason = MoneyQuiet.settling;
      } else {
        final values = _sceneValues();
        final last = _lastSpoke;
        if (values.isEmpty) {
          _pendingSince = null;
          reason = MoneyQuiet.alreadySaid;
        } else if (_sameValues(values, _lastValues) && last != null && now - last < settings.repeatCooldown) {
          // نفس المشهد اتقال من شوية: يستنى المهلة تخلص ويقوله (لو لسه قدامه)، مايلغيهوش.
          reason = MoneyQuiet.cooldown;
        } else {
          _pendingSince = null;
          speech.add(MoneySpeech.scene(values));
          _lastValues = values;
          _lastSpoke = now;
        }
      }
    }

    // «مش متأكد»: لكل ورقة مش واثق منها ولسه ماتقالتش، حتى لو فيه ورقة تانية اتقالت.
    final unsure = _unsureBills(held: true, now: now);
    if (unsure.isNotEmpty) {
      final last = _lastUnsure;
      if (last == null || now - last >= settings.unsureRepeat) {
        speech.add(_unsureSpeech(unsure, otherBill: _sceneValues().isNotEmpty));
        _lastUnsure = now;
      } else {
        reason ??= MoneyQuiet.unsureRepeat;
      }
    } else if (_bills.any((b) => b.seenNow && b.unsureSince != null)) {
      reason ??= MoneyQuiet.unsureHold;
    }

    if (speech.isNotEmpty) {
      _quiet = MoneyQuiet.spoke;
    } else {
      _quiet = reason ?? _idleReason();
    }
    return speech;
  }

  MoneyQuiet _idleReason() {
    final seen = _bills.where((b) => b.seenNow).toList();
    if (seen.isEmpty) return MoneyQuiet.noBills;
    if (seen.any((b) => b.collecting(settings))) return MoneyQuiet.collecting;
    if (seen.every((b) => b.verdict(settings)?.value == null && b.saidValue == null)) return MoneyQuiet.notMoney;
    return MoneyQuiet.alreadySaid;
  }

  /// قيم الورق الواثق منه **قدام الكاميرا دلوقتي**، من الأكبر للأصغر. الورقة اللي مااتشافتش
  /// flipMissedFrames لقطات ورا بعض مابتتحسبش (اتشالت، أو اتقلبت واتحركت وبقت ورقة جديدة)،
  /// عشان ورقة واحدة ماتتعدّش مرتين والمجموع مايطلعش غلط.
  List<int> _sceneValues() => [
    for (final b in _bills)
      if (b.missed < settings.flipMissedFrames) ?b.saidValue,
  ]..sort((a, b) => b.compareTo(a));

  /// الورق المش واثق منه ولسه ماتقالش. [held]: فضل كده unsureHold.
  List<_Bill> _unsureBills({required bool held, required Duration now}) {
    final out = <_Bill>[];
    for (final b in _bills) {
      if (b.saidValue != null) continue;
      final v = b.verdict(settings);
      if (v == null || v.value == null || v.average >= settings.high) continue;
      if (held) {
        final since = b.unsureSince;
        if (!b.seenNow || since == null || now - since < settings.unsureHold) continue;
      }
      out.add(b);
    }
    return out;
  }

  MoneySpeech _unsureSpeech(List<_Bill> unsure, {required bool otherBill}) {
    final top = unsure.map((b) => b.verdict(settings)!.average).reduce(math.max);
    return top >= settings.low
        ? MoneySpeech.unsureCloser(otherBill: otherBill)
        : MoneySpeech.unsureTip(otherBill: otherBill);
  }

  static bool _sameValues(List<int> a, List<int>? b) {
    if (b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// لقطة اتشافت فيها الورقة: القيمة (null = مش فلوس مصرية) والثقة.
class _Look {
  const _Look(this.value, this.confidence);

  final int? value;
  final double confidence;
}

class _Verdict {
  const _Verdict(this.value, this.average);

  final int? value;
  final double average;
}

/// ورقة بنتابعها.
class _Bill {
  _Bill(this.id, this.box);

  final int id;
  Box box;
  Duration lastSeen = Duration.zero;
  bool seenNow = false;

  /// عدد اللقطات اللي مااتشافتش فيها ورا بعض.
  int missed = 0;
  int lastClass = 0;
  double lastConfidence = 0;

  /// آخر averageFrames لقطات.
  final List<_Look> window = [];

  /// القيمة اللي اتقالت (الورقة جزء من المشهد).
  int? saidValue;

  /// اتقدّمت تاني (اتقلبت أو اتشالت ورجعت): مستنية حكم من لقطات جديدة.
  bool fresh = false;

  /// حجم المربع وهي واثق منها، ومن إمتى صغر.
  double refArea = 0;
  int shrunkFrames = 0;

  /// من إمتى مش واثق منها من غير انقطاع.
  Duration? unsureSince;

  void represent() {
    window.clear();
    fresh = true;
    unsureSince = null;
  }

  /// بتتجمّعلها لقطات عشان حكم جديد.
  bool collecting(MoneySettings s) => seenNow && window.length < s.averageFrames && (saidValue == null || fresh);

  /// لكل قيمة: مجموع ثقتها ÷ عدد اللقطات (اللقطة اللي فيها قيمة تانية = صفر). null لحد ما اللقطات تكمل.
  _Verdict? verdict(MoneySettings s) {
    if (window.length < s.averageFrames) return null;
    final sums = <int?, double>{};
    for (final look in window) {
      sums[look.value] = (sums[look.value] ?? 0) + look.confidence;
    }
    final best = sums.entries.reduce((a, b) => b.value > a.value ? b : a);
    return _Verdict(best.key, best.value / window.length);
  }

  BillView view(MoneySettings s) {
    final v = verdict(s);
    final BillState state;
    if (v == null) {
      state = saidValue != null && !fresh ? BillState.confident : BillState.collecting;
    } else if (v.value == null) {
      state = BillState.notMoney;
    } else if (v.average >= s.high || (saidValue != null && !fresh)) {
      state = BillState.confident;
    } else {
      state = BillState.unsure;
    }
    return BillView(
      id: id,
      box: box,
      seenNow: seenNow,
      classIndex: lastClass,
      confidence: lastConfidence,
      average: v?.average,
      frames: window.length,
      state: state,
      saidValue: saidValue,
    );
  }
}
