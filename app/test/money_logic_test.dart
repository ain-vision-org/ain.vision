// منطق الفلوس في «شوف» بنتايج وهمية (docs/analysis/06-money-logic.md جزء 9.1، T11a).
// الإعدادات الحقيقية: العالي 0.90، والواطي 0.65، والدوشة 0.40، والحكم من متوسط 3 لقطات،
// والقلبة = لقطتين مااتشافتش فيهم، ومهلة تكرار نفس المشهد ثانيتين، والاستنى للورق التاني 0.6 ثانية،
// و«مش متأكد» بعد ثانية ومش قبل 5 ثواني من آخر مرة، والورقة تتنسى بعد ثانية ونص.
// اللقطات كل 200 مللي (5 لقطات في الثانية).
import 'package:ain/money/money_logic.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

// أرقام الفئات بترتيب money.json.
const egp5 = 0, egp10 = 1, egp20 = 2, egp50 = 3, egp100 = 4, egp200 = 5, egp10Plastic = 6, notEgp = 8;

final say10 = MoneySpeech.value(10);
final say20 = MoneySpeech.value(20);
final say50 = MoneySpeech.value(50);
const closer = MoneySpeech.unsureCloser();
const tip = MoneySpeech.unsureTip();

Duration ms(int n) => Duration(milliseconds: n);

/// ورقة في مكان [x] من الشمال (عرضها 0.25 من اللقطة).
Box place(double x, {double width = 0.25}) => Box(x, 0.3, x + width, 0.7);

/// الموديل شاف ورقة [cls] بثقة [conf] في مكان [x].
Detection bill(int cls, double conf, [double x = 0.1]) => Detection(cls, conf, place(x));

void main() {
  late MoneyLogic logic;
  setUp(() => logic = MoneyLogic(realSettings()));

  List<MoneySpeech> frame(int atMs, [List<Detection> d = const []]) => logic.update(d, ms(atMs));

  /// نفس اللقطة كل 200 مللي من [fromMs] لحد [toMs]، وبيرجع كل اللي اتقال.
  List<MoneySpeech> frames(int fromMs, int toMs, [List<Detection> d = const []]) => [
    for (var t = fromMs; t <= toMs; t += 200) ...frame(t, d),
  ];

  group('offline counting session', () {
    test('adds confident notes once per presentation and waits for a sustained clear view', () {
      logic.startCount();
      final group = [bill(egp50, 0.95), bill(egp20, 0.95, 0.5)];
      expect(frames(0, 400, group), [const MoneySpeech.count(70, [50, 20])]);
      expect(frames(600, 1200), isEmpty);
      expect(frames(1400, 1800, [bill(egp50, 0.95, 0.7)]), isEmpty);
      expect(frames(2000, 3600), [const MoneySpeech.countReady()]);
      expect(frames(3800, 4200, [bill(egp50, 0.95)]), [const MoneySpeech.count(120, [50])]);
      expect(logic.endCount(), 120);
    });

    test('uncertain notes stay out of the sum and reset clears it', () {
      logic.startCount();
      final group = [bill(egp10, 0.95), bill(egp20, 0.7, 0.5)];
      expect(frames(0, 400, group), [const MoneySpeech.count(10, [10])]);
      expect(frames(600, 1600, group), [const MoneySpeech.unsureCloser(otherBill: true)]);
      expect(logic.repeat(ms(1600)), [const MoneySpeech.count(10)]);
      logic.startCount();
      expect(logic.repeat(ms(1800)), [const MoneySpeech.count(0)]);
    });

    test('a camera interruption preserves the total and cannot re-add the same view', () {
      logic.startCount();
      final note = [bill(egp50, 0.95)];
      frames(0, 400, note);
      logic.reset();
      expect(frames(2000, 3000, note), isEmpty);
      expect(logic.repeat(ms(3000)), [const MoneySpeech.count(50)]);
    });
  });

  group('ورقة واحدة', () {
    test('واثق: بتتقال بعد 3 لقطات (متوسطهم)، مش من أول لقطة', () {
      expect(frames(0, 200, [bill(egp50, 0.95)]), isEmpty);
      expect(logic.quiet, MoneyQuiet.collecting);
      expect(frame(400, [bill(egp50, 0.95)]), [say50]);
      expect(logic.quiet, MoneyQuiet.spoke);
    });

    test('على الحد العالي بالظبط (متوسط 0.90): بتتقال', () {
      expect(frames(0, 400, [bill(egp50, 0.90)]), [say50]);
    });

    test('لقطة واحدة عالية وسط لقطات واطية: مابيقولش رقم', () {
      final said = [
        ...frame(0, [bill(egp50, 0.60)]),
        ...frame(200, [bill(egp50, 0.99)]),
        ...frame(400, [bill(egp50, 0.60)]),
        ...frames(600, 3000, [bill(egp50, 0.60)]),
      ];
      expect(said, isNot(contains(say50)));
    });

    test('ماتتقالش تاني طول ما هي قدام الكاميرا، حتى لو الثقة نزلت تحت الحد', () {
      expect(frames(0, 400, [bill(egp50, 0.95)]), [say50]);
      expect(frames(600, 10000, [bill(egp50, 0.95)]), isEmpty);
      expect(logic.quiet, MoneyQuiet.alreadySaid);
      expect(frames(10200, 16000, [bill(egp50, 0.70)]), isEmpty);
      expect(frames(16200, 18000, [bill(egp50, 0.95)]), isEmpty);
    });

    test('الموديل فوّت لقطة واحدة: ماتتقالش تاني (مش قلبة)', () {
      frames(0, 400, [bill(egp50, 0.95)]);
      for (var t = 600; t <= 12000; t += 600) {
        frame(t); // لقطة من كل 3 مفيهاش ورق
        expect([
          ...frame(t + 200, [bill(egp50, 0.95)]),
          ...frame(t + 400, [bill(egp50, 0.95)]),
        ], isEmpty);
      }
    });

    test('الورقة بتتحرك شوية في إيد المستخدم: نفس الورقة، ماتتقالش تاني', () {
      frames(0, 400, [bill(egp50, 0.95)]);
      final said = [
        for (var i = 1; i <= 30; i++) ...frame(400 + 200 * i, [bill(egp50, 0.95, 0.1 + 0.01 * (i % 10))]),
      ];
      expect(said, isEmpty);
    });

    test('اختفت أكتر من ثانية ونص ورجعت: ورقة جديدة وبتتقال تاني', () {
      frames(0, 400, [bill(egp50, 0.95)]);
      frames(600, 2200); // مفيش ورق 1.8 ثانية
      expect(frames(2400, 2800, [bill(egp50, 0.95)]), [say50]);
    });

    test('تحت حد الدوشة مابيتحسبش إن الورقة لسه موجودة', () {
      frames(0, 400, [bill(egp50, 0.95)]);
      frames(600, 2200, [bill(egp50, 0.30)]);
      expect(frames(2400, 2800, [bill(egp50, 0.95)]), [say50]);
    });

    test('البلاستيك زي الورق: «دي عشرة جنيه»', () {
      expect(frames(0, 400, [bill(egp10Plastic, 0.95)]), [say10]);
    });

    test('كل الفئات بقيمتها', () {
      for (final (cls, value) in [(egp5, 5), (egp10, 10), (egp20, 20), (egp50, 50), (egp100, 100), (egp200, 200)]) {
        logic.reset();
        expect(frames(0, 400, [bill(cls, 0.99)]), [MoneySpeech.value(value)]);
      }
    });

    test('الموديل متلخبط بين العشرة الورق والبلاستيك على نفس الورقة: نفس القيمة، بتتقال مرة واحدة', () {
      final said = [
        for (var t = 0; t <= 4000; t += 200) ...frame(t, [bill(t % 400 == 0 ? egp10 : egp10Plastic, 0.95)]),
      ];
      expect(said, [say10]);
    });

    test('not_egp بيتجاهل (T11 هيقول «مش فلوس مصرية»)', () {
      expect(frames(0, 8000, [bill(notEgp, 0.99)]), isEmpty);
      expect(logic.quiet, MoneyQuiet.notMoney);
      expect(frames(8200, 16000, [bill(notEgp, 0.50)]), isEmpty);
    });

    test('رقم فئة مش موجود في الإعدادات: بيتجاهل', () {
      expect(frames(0, 3000, [bill(99, 0.99), bill(-1, 0.99, 0.6)]), isEmpty);
      expect(logic.quiet, MoneyQuiet.noBills);
    });

    test('reset (التطبيق راح الخلفية): الورقة بتتقال تاني لما يرجع', () {
      frames(0, 400, [bill(egp50, 0.95)]);
      logic.reset();
      expect(frames(600, 1000, [bill(egp50, 0.95)]), [say50]);
    });
  });

  group('ورقة بتتقلب', () {
    test('اتقلبت (اختفت كذا لقطة) بعد مهلة التكرار: بتتقال تاني من غير ما تتبعد خالص', () {
      expect(frames(0, 400, [bill(egp50, 0.95)]), [say50]);
      frames(600, 1800, [bill(egp50, 0.95)]);
      frames(2000, 2400); // بتتقلب: 3 لقطات مش باينة
      expect(frames(2600, 2800, [bill(egp50, 0.95)]), isEmpty); // بيجمّع لقطات جديدة
      expect(frame(3000, [bill(egp50, 0.95)]), [say50]);
    });

    test('اتقلبت والمربع بيضيق وهي لسه باينة: بتتقال تاني لما ترجع لحجمها', () {
      expect(frames(0, 400, [bill(egp50, 0.95)]), [say50]);
      frames(600, 2000, [bill(egp50, 0.95)]);
      // الحرف: المربع رفيع في نفس المكان.
      final edge = Detection(egp50, 0.55, Box(0.2, 0.3, 0.25, 0.7));
      expect(frames(2200, 2400, [edge]), isEmpty);
      expect(frames(2600, 3000, [bill(egp50, 0.95)]), [say50]);
    });

    test('اتقلبت بسرعة قبل مهلة التكرار: بتستنى المهلة تخلص وبعدين تتقال (مش بتضيع)', () {
      expect(frames(0, 400, [bill(egp50, 0.95)]), [say50]);
      frames(600, 800);
      expect(frames(1000, 2200, [bill(egp50, 0.95)]), isEmpty);
      expect(logic.quiet, MoneyQuiet.cooldown);
      expect(frame(2400, [bill(egp50, 0.95)]), [say50]); // ثانيتين من آخر مرة
      expect(frames(2600, 8000, [bill(egp50, 0.95)]), isEmpty);
    });

    test('اتقلبت واتحركت (مربعها الجديد بعيد عن القديم): ماتتعدّش ورقتين', () {
      expect(frames(0, 400, [bill(egp50, 0.95, 0.05)]), [say50]);
      frames(600, 1800, [bill(egp50, 0.95, 0.05)]);
      frames(2000, 2200); // بتتقلب
      final said = frames(2400, 6000, [bill(egp50, 0.95, 0.65)]);
      expect(said, [say50]);
      expect(said, isNot(contains(const MoneySpeech.scene([50, 50]))));
    });

    test('الوش التاني طلع قيمة تانية: بتتقال على طول من غير مهلة', () {
      expect(frames(0, 400, [bill(egp20, 0.95)]), [say20]);
      frames(600, 800);
      expect(frames(1000, 1400, [bill(egp50, 0.95)]), [say50]);
    });

    test('الورقة اتقالت غلط وبعدين الموديل بقى واثق في قيمة تانية وهي ثابتة: بتتقال القيمة الجديدة', () {
      expect(frames(0, 400, [bill(egp20, 0.95)]), [say20]);
      expect(frames(600, 1000, [bill(egp50, 0.95)]), [say50]);
    });

    test('ورقة مش متأكد منها اتقلبت وبقى واثق: بتتقال على طول', () {
      expect(frames(0, 1400, [bill(egp50, 0.70)]), [closer]);
      frames(1600, 1800);
      expect(frames(2000, 2400, [bill(egp50, 0.95)]), [say50]);
    });
  });

  group('كذا ورقة', () {
    test('ورقتين نفس القيمة: جملة واحدة فيها الاتنين', () {
      expect(frames(0, 400, [bill(egp20, 0.95, 0.05), bill(egp20, 0.93, 0.6)]), [
        const MoneySpeech.scene([20, 20]),
      ]);
      expect(frames(600, 6000, [bill(egp20, 0.95, 0.05), bill(egp20, 0.93, 0.6)]), isEmpty);
    });

    test('تلات ورقات مختلفة: جملة واحدة من الأكبر للأصغر', () {
      final three = [bill(egp20, 0.95, 0.0), bill(egp50, 0.96, 0.35), bill(egp10Plastic, 0.92, 0.7)];
      expect(frames(0, 400, three), [
        const MoneySpeech.scene([50, 20, 10]),
      ]);
      expect(frames(600, 6000, three), isEmpty);
    });

    test('ورقة اتحطت بعد التانية بلقطة: بيستنى ويقول جملة واحدة مش اتنين', () {
      final said = [
        ...frame(0, [bill(egp50, 0.95, 0.05)]),
        ...frame(200, [bill(egp50, 0.95, 0.05), bill(egp20, 0.95, 0.6)]),
        ...frame(400, [bill(egp50, 0.95, 0.05), bill(egp20, 0.95, 0.6)]),
      ];
      expect(said, isEmpty);
      expect(logic.quiet, MoneyQuiet.settling);
      expect(frame(600, [bill(egp50, 0.95, 0.05), bill(egp20, 0.95, 0.6)]), [
        const MoneySpeech.scene([50, 20]),
      ]);
    });

    test('ورقة جديدة جنب ورقة اتقالت: المشهد كله بيتقال تاني', () {
      expect(frames(0, 400, [bill(egp50, 0.95, 0.05)]), [say50]);
      frames(600, 1000, [bill(egp50, 0.95, 0.05)]);
      expect(frames(1200, 1600, [bill(egp50, 0.95, 0.05), bill(egp20, 0.95, 0.6)]), [
        const MoneySpeech.scene([50, 20]),
      ]);
    });

    test('شال خمسين وحط عشرين بسرعة: «دي عشرين» مش «خمسين وعشرين»', () {
      expect(frames(0, 400, [bill(egp50, 0.95, 0.05)]), [say50]);
      frame(600);
      final said = frames(800, 1200, [bill(egp20, 0.95, 0.6)]);
      expect(said, [say20]);
    });

    test('ورقة اتشالت من الاتنين: مابيقولش حاجة', () {
      frames(0, 400, [bill(egp50, 0.95, 0.05), bill(egp20, 0.95, 0.6)]);
      expect(frames(600, 6000, [bill(egp50, 0.95, 0.05)]), isEmpty);
    });

    test('ورقتين جنب بعض بيتابعوا كل واحدة لوحدها حتى لو الموديل بيدّيهم بترتيب مختلف', () {
      final a = bill(egp20, 0.95, 0.05), b = bill(egp20, 0.95, 0.6);
      final said = [
        for (var t = 0; t <= 4000; t += 200) ...frame(t, t % 400 == 0 ? [a, b] : [b, a]),
      ];
      expect(said, [
        const MoneySpeech.scene([20, 20]),
      ]);
    });

    test('ورقتين بيتلمّسوا: لسه ورقتين', () {
      final said = frames(0, 400, [
        Detection(egp50, 0.95, Box(0.1, 0.3, 0.4, 0.7)),
        Detection(egp50, 0.95, Box(0.38, 0.3, 0.68, 0.7)),
      ]);
      expect(said, [
        const MoneySpeech.scene([50, 50]),
      ]);
    });
  });

  group('«مش متأكد»', () {
    test('المتوسط بين الحدّين: «قرّب الورقة» بعد ثانية من الحكم', () {
      expect(frames(0, 1200, [bill(egp50, 0.80)]), isEmpty);
      expect(logic.quiet, MoneyQuiet.unsureHold);
      expect(frame(1400, [bill(egp50, 0.80)]), [closer]);
    });

    test('على الحد الواطي بالظبط (0.65): «قرّب الورقة»', () {
      expect(frames(0, 1400, [bill(egp50, 0.65)]), [closer]);
    });

    test('بين حد الدوشة والحد الواطي: النصيحة (نوّر/اقلب)', () {
      expect(frames(0, 1400, [bill(egp50, 0.50)]), [tip]);
    });

    test('على حد الدوشة بالظبط (0.40): النصيحة', () {
      expect(frames(0, 1400, [bill(egp50, 0.40)]), [tip]);
    });

    test('تحت حد الدوشة: يسكت خالص', () {
      expect(frames(0, 20000, [bill(egp50, 0.39)]), isEmpty);
    });

    test('الموديل متلخبط بين قيمتين على نفس الورقة: «مش متأكد» مش رقم', () {
      final said = [
        for (var t = 0; t <= 1400; t += 200) ...frame(t, [bill(t % 400 == 0 ? egp20 : egp50, 0.95)]),
      ];
      expect(said, [tip]);
    });

    test('ماتتقالش قبل 5 ثواني من آخر مرة، وبعدها تتقال تاني', () {
      expect(frames(0, 6200, [bill(egp50, 0.80)]), [closer]); // عند 1.4 ثانية بس
      expect(frame(6400, [bill(egp50, 0.80)]), [closer]);
      expect(logic.quiet, MoneyQuiet.spoke);
      expect(frame(6600, [bill(egp50, 0.80)]), isEmpty);
      expect(logic.quiet, MoneyQuiet.unsureRepeat);
    });

    test('لو الورقة اختفت لحظة: الاستنى بيبدأ من الأول', () {
      frames(0, 1000, [bill(egp50, 0.80)]);
      frame(1200); // لقطة مفيهاش ورق
      expect(frames(1400, 2200, [bill(egp50, 0.80)]), isEmpty);
      expect(frame(2400, [bill(egp50, 0.80)]), [closer]);
    });

    test('ورقة واثق منها وورقة تانية مش واثق منها: الاتنين بيتقالوا، و«مش متأكد» بتقول إنها التانية', () {
      final two = [bill(egp50, 0.95, 0.05), bill(egp10, 0.75, 0.6)];
      expect(frames(0, 400, two), [say50]);
      expect(frames(600, 1200, two), isEmpty);
      expect(frame(1400, two), [const MoneySpeech.unsureCloser(otherBill: true)]);
    });

    test('نفس الكلام بالنصيحة لو الورقة التانية ثقتها واطية', () {
      final two = [bill(egp50, 0.95, 0.05), bill(egp10, 0.50, 0.6)];
      expect(frames(0, 1400, two), [say50, const MoneySpeech.unsureTip(otherBill: true)]);
    });

    test('الورقة اللي اتقالت لو ثقتها نزلت: ماتتقالش عليها «مش متأكد»', () {
      frames(0, 400, [bill(egp50, 0.95)]);
      expect(frames(600, 8000, [bill(egp50, 0.70)]), isEmpty);
    });

    test('بقى واثق بعد «مش متأكد»: بيقول الرقم على طول', () {
      expect(frames(0, 1400, [bill(egp50, 0.80)]), [closer]);
      expect(frames(1600, 2000, [bill(egp50, 0.95)]), [say50]);
    });
  });

  group('ثقة بتطلع وتنزل حوالين الحد العالي', () {
    /// الثقة بتتبدّل كل لقطة بين [a] و[b] من [fromMs] لحد [toMs].
    List<MoneySpeech> wobble(double a, double b, int fromMs, int toMs) => [
      for (var t = fromMs; t <= toMs; t += 200) ...frame(t, [bill(egp50, (t ~/ 200).isEven ? a : b)]),
    ];

    test('بتبدأ فوق (المتوسط 0.903): بتتقال مرة واحدة بس، ومفيش «مش متأكد»', () {
      expect(wobble(0.92, 0.87, 0, 20000), [say50]);
    });

    test('بتبدأ تحت (المتوسط 0.887 وبعدين 0.903): بتتقال مرة واحدة بس، ومفيش «مش متأكد»', () {
      expect(wobble(0.87, 0.92, 0, 20000), [say50]);
    });

    test('المتوسط دايمًا تحت الحد (0.89 و0.87): «مش متأكد» بس، مفيش رقم ومفيش تذبذب', () {
      final said = wobble(0.91, 0.85, 0, 4800);
      expect(said, [closer]);
    });

    test('لقطة واحدة تحت حد الدوشة وسط لقطات عالية: مابتأثرش', () {
      final said = [
        for (var t = 0; t <= 6000; t += 200) ...frame(t, [bill(egp50, t == 1000 ? 0.30 : 0.95)]),
      ];
      expect(said, [say50]);
    });
  });

  group('الضغطة على الشاشة', () {
    test('بتعيد المشهد على طول، حتى جوه مهلة التكرار', () {
      frames(0, 400, [bill(egp20, 0.95, 0.05), bill(egp20, 0.95, 0.6)]);
      expect(logic.repeat(ms(500)), [
        const MoneySpeech.scene([20, 20]),
      ]);
      expect(logic.repeat(ms(600)), [
        const MoneySpeech.scene([20, 20]),
      ]);
    });

    test('مفيش ورق: «مش شايف فلوس»', () {
      expect(logic.repeat(ms(0)), [const MoneySpeech.nothing()]);
      frames(0, 600, [bill(egp50, 0.30)]);
      expect(logic.repeat(ms(700)), [const MoneySpeech.nothing()]);
    });

    test('فيه ورقة مش متأكد منها: «مش متأكد» من غير ما يستنى', () {
      frames(0, 400, [bill(egp50, 0.95, 0.05), bill(egp10, 0.75, 0.6)]);
      expect(logic.repeat(ms(500)), [say50, const MoneySpeech.unsureCloser(otherBill: true)]);
    });

    test('ورقة لسه بيتجمّعلها لقطات: «مش شايف فلوس» لحد ما يحكم', () {
      frame(0, [bill(egp50, 0.95)]);
      expect(logic.repeat(ms(100)), [const MoneySpeech.nothing()]);
    });

    test('بعد الضغطة: التغيير اللي كان مستني ماتقالش تاني لوحده', () {
      frame(0, [bill(egp50, 0.95, 0.05)]);
      frames(200, 400, [bill(egp50, 0.95, 0.05), bill(egp20, 0.95, 0.6)]); // مستني العشرين
      expect(logic.repeat(ms(450)), [say50]);
      expect(frames(600, 1000, [bill(egp50, 0.95, 0.05), bill(egp20, 0.95, 0.6)]), [
        const MoneySpeech.scene([50, 20]),
      ]);
    });
  });

  group('التشخيص', () {
    test('كل ورقة بمكانها وحالتها ومتوسطها', () {
      frames(0, 400, [bill(egp50, 0.95, 0.05), bill(egp10, 0.75, 0.6)]);
      final bills = logic.bills;
      expect(bills, hasLength(2));
      final fifty = bills.firstWhere((b) => b.classIndex == egp50);
      expect(fifty.state, BillState.confident);
      expect(fifty.saidValue, 50);
      expect(fifty.average, closeTo(0.95, 1e-9));
      expect(fifty.frames, 3);
      expect(fifty.box.left, 0.05);
      final ten = bills.firstWhere((b) => b.classIndex == egp10);
      expect(ten.state, BillState.unsure);
      expect(ten.saidValue, isNull);
    });

    test('ورقة لسه بتتجمّعلها لقطات: «بيجمّع» ومفيش متوسط', () {
      frame(0, [bill(egp50, 0.95)]);
      expect(logic.bills.single.state, BillState.collecting);
      expect(logic.bills.single.average, isNull);
      expect(logic.bills.single.frames, 1);
    });
  });
}
