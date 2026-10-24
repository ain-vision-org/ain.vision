// منطق الفلوس بنتايج وهمية (docs/analysis/06-money-logic.md، T07).
// الإعدادات الحقيقية: العالي 0.90، والواطي 0.65، والدوشة 0.40، والاختفاء 1.5 ثانية،
// و«مش متأكد» بعد ثانية ومش قبل 5 ثواني من آخر مرة.
import 'package:ain/money/money_logic.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

// أرقام الفئات بترتيب money.json.
const egp5 = 0, egp10 = 1, egp20 = 2, egp50 = 3, egp200 = 5, egp10Plastic = 6, notEgp = 8;

const say10 = MoneySpeech.value(10);
const say50 = MoneySpeech.value(50);
const closer = MoneySpeech.unsureCloser();
const tip = MoneySpeech.unsureTip();

Duration ms(int n) => Duration(milliseconds: n);

void main() {
  late MoneyLogic logic;
  setUp(() => logic = MoneyLogic(realSettings()));

  List<MoneySpeech> frame(int atMs, [List<Detection> d = const []]) => logic.update(d, ms(atMs));

  /// نفس اللقطة كل 200 مللي من [fromMs] لحد [toMs]، وبيرجع كل اللي اتقال.
  List<MoneySpeech> frames(int fromMs, int toMs, [List<Detection> d = const []]) => [
    for (var t = fromMs; t <= toMs; t += 200) ...frame(t, d),
  ];

  group('الورقة الواثقين منها', () {
    test('فوق الحد العالي: بتتقال فورًا', () {
      expect(frame(0, [const Detection(egp50, 0.95)]), [say50]);
    });

    test('على الحد العالي بالظبط (0.90): بتتقال', () {
      expect(frame(0, [const Detection(egp50, 0.90)]), [say50]);
    });

    test('ماتتقالش تاني طول ما هي قدام الكاميرا، حتى لو الثقة نزلت شوية', () {
      expect(frame(0, [const Detection(egp50, 0.95)]), [say50]);
      expect(frames(200, 10000, [const Detection(egp50, 0.95)]), isEmpty);
      expect(frames(10200, 12000, [const Detection(egp50, 0.70)]), isEmpty);
      expect(frames(12200, 14000, [const Detection(egp50, 0.95)]), isEmpty);
    });

    test('اختفت أكتر من ثانية ونص وظهرت: بتتقال تاني', () {
      frame(0, [const Detection(egp50, 0.95)]);
      frames(200, 1800); // مفيش ورق 1.8 ثانية
      expect(frame(2000, [const Detection(egp50, 0.95)]), [say50]);
    });

    test('اختفت أقل من ثانية ونص (الموديل فوّتها كام لقطة): ماتتقالش تاني', () {
      frame(0, [const Detection(egp50, 0.95)]);
      frames(200, 1400);
      expect(frame(1500, [const Detection(egp50, 0.95)]), isEmpty);
    });

    test('تحت حد الدوشة مابيتحسبش إن الورقة لسه موجودة', () {
      frame(0, [const Detection(egp50, 0.95)]);
      frames(200, 1800, [const Detection(egp50, 0.30)]);
      expect(frame(2000, [const Detection(egp50, 0.95)]), [say50]);
    });

    test('ورقتين مختلفين في نفس اللقطة: الاتنين بيتقالوا', () {
      expect(frame(0, [const Detection(egp50, 0.95), const Detection(egp10, 0.92)]), [say50, say10]);
    });

    test('ورقة جديدة جنب ورقة اتقالت: الجديدة بس بتتقال', () {
      frame(0, [const Detection(egp50, 0.95)]);
      expect(frame(200, [const Detection(egp50, 0.95), const Detection(egp10, 0.95)]), [say10]);
    });

    test('ورقتين من نفس الفئة: بتتقال مرة واحدة (التكرار بالفئة)', () {
      expect(frame(0, [const Detection(egp50, 0.95), const Detection(egp50, 0.93)]), [say50]);
    });

    test('البلاستيك زي الورق: «دي عشرة جنيه»', () {
      expect(frame(0, [const Detection(egp10Plastic, 0.95)]), [say10]);
    });

    test('كل الفئات بقيمتها', () {
      for (final (cls, value) in [(egp5, 5), (egp10, 10), (egp20, 20), (egp50, 50), (4, 100), (egp200, 200)]) {
        logic.reset();
        expect(frame(0, [Detection(cls, 0.99)]), [MoneySpeech.value(value)]);
      }
    });

    test('الموديل اتلخبط بين العشرة الورق والبلاستيك على نفس الورقة: بتتقال مرة واحدة', () {
      expect(frame(0, [const Detection(egp10, 0.95)]), [say10]);
      expect(frame(200, [const Detection(egp10Plastic, 0.95)]), isEmpty);
      expect(frames(400, 3000, [const Detection(egp10, 0.95)]), isEmpty);
    });

    test('not_egp بيتجاهل (مااتدرّبش في T07)', () {
      expect(frames(0, 8000, [const Detection(notEgp, 0.99)]), isEmpty);
      expect(frames(8200, 16000, [const Detection(notEgp, 0.50)]), isEmpty);
    });

    test('رقم فئة مش موجود في الإعدادات: بيتجاهل', () {
      expect(frames(0, 3000, [const Detection(99, 0.99), const Detection(-1, 0.99)]), isEmpty);
    });

    test('reset (التطبيق راح الخلفية): الورقة بتتقال تاني لما يرجع', () {
      frame(0, [const Detection(egp50, 0.95)]);
      logic.reset();
      expect(frame(200, [const Detection(egp50, 0.95)]), [say50]);
    });
  });

  group('«مش متأكد»', () {
    test('بين الحدّين: «قرّب الورقة» بعد حوالي ثانية بس', () {
      expect(frames(0, 800, [const Detection(egp50, 0.80)]), isEmpty);
      expect(frame(1000, [const Detection(egp50, 0.80)]), [closer]);
    });

    test('على الحد الواطي بالظبط (0.65): «قرّب الورقة»', () {
      frames(0, 800, [const Detection(egp50, 0.65)]);
      expect(frame(1000, [const Detection(egp50, 0.65)]), [closer]);
    });

    test('بين حد الدوشة والحد الواطي: النصيحة (نوّر/اقلب)', () {
      frames(0, 800, [const Detection(egp50, 0.50)]);
      expect(frame(1000, [const Detection(egp50, 0.50)]), [tip]);
    });

    test('على حد الدوشة بالظبط (0.40): النصيحة', () {
      frames(0, 800, [const Detection(egp50, 0.40)]);
      expect(frame(1000, [const Detection(egp50, 0.40)]), [tip]);
    });

    test('تحت حد الدوشة: يسكت خالص', () {
      expect(frames(0, 20000, [const Detection(egp50, 0.39)]), isEmpty);
    });

    test('أكتر من ورقة مش متأكد منها: الجملة على حسب أعلى ثقة', () {
      frames(0, 800, [const Detection(egp50, 0.50), const Detection(egp10, 0.70)]);
      expect(frame(1000, [const Detection(egp50, 0.50), const Detection(egp10, 0.70)]), [closer]);
    });

    test('ماتتقالش قبل 5 ثواني من آخر مرة، وبعدها تتقال تاني', () {
      final all = frames(0, 5800, [const Detection(egp50, 0.80)]);
      expect(all, [closer]); // اتقالت عند ثانية بس
      expect(frame(6000, [const Detection(egp50, 0.80)]), [closer]); // 5 ثواني بعد آخر مرة
    });

    test('لو الورقة اختفت لحظة: العدّ بيبدأ من الأول', () {
      frames(0, 600, [const Detection(egp50, 0.80)]);
      frame(800); // لقطة مفيهاش ورق
      expect(frames(1000, 1800, [const Detection(egp50, 0.80)]), isEmpty);
      expect(frame(2000, [const Detection(egp50, 0.80)]), [closer]);
    });

    test('مش وفيه ورقة لسه متقال عليها رقم', () {
      frame(0, [const Detection(egp50, 0.95)]);
      expect(frames(200, 8000, [const Detection(egp50, 0.95), const Detection(egp10, 0.70)]), isEmpty);
    });

    test('الورقة اللي اتقالت لو ثقتها نزلت: ماتتقالش عليها «مش متأكد»', () {
      frame(0, [const Detection(egp50, 0.95)]);
      expect(frames(200, 8000, [const Detection(egp50, 0.70)]), isEmpty);
    });

    test('بعد ما الورقة اللي اتقالت تختفي: «مش متأكد» ترجع تشتغل', () {
      frame(0, [const Detection(egp50, 0.95)]);
      final later = frames(1800, 4000, [const Detection(egp10, 0.70)]);
      expect(later, [closer]);
    });

    test('بقى واثق بعد «مش متأكد»: بيقول الرقم على طول', () {
      frames(0, 1000, [const Detection(egp50, 0.80)]);
      expect(frame(1200, [const Detection(egp50, 0.95)]), [say50]);
    });
  });
}
