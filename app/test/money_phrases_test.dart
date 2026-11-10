// جمل الفلوس بالمصري من ملف الجمل (T11a): جملة المشهد، والأرقام بالكلام، و«مش متأكد».
import 'package:ain/l10n/app_localizations_ar.dart';
import 'package:ain/money/money_logic.dart';
import 'package:ain/money/money_phrases.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final s = AppStringsAr();
  String say(List<int> values) => moneyPhrase(s, MoneySpeech.scene(values));

  group('جملة المشهد', () {
    test('ورقة واحدة: «دي خمسين جنيه»', () {
      expect(say([50]), 'دي خمسين جنيه');
      expect(say([200]), 'دي ميتين جنيه');
    });

    test('ورقتين بعشرين', () {
      expect(say([20, 20]), 'قدامك ورقتين بعشرين، مجموعهم أربعين جنيه');
    });

    test('تلات ورقات مختلفة', () {
      expect(say([50, 20, 10]), 'قدامك ورقة بخمسين وورقة بعشرين وورقة بعشرة، مجموعهم تمانين جنيه');
    });

    test('ورقة وورقتين', () {
      expect(say([50, 20, 20]), 'قدامك ورقة بخمسين وورقتين بعشرين، مجموعهم تسعين جنيه');
    });

    test('تلات ورقات بمية', () {
      expect(say([100, 100, 100]), 'قدامك تلات ورقات بمية، مجموعهم تلتمية جنيه');
    });

    test('مجموع فيه آحاد وعشرات', () {
      expect(say([20, 5]), 'قدامك ورقة بعشرين وورقة بخمسة، مجموعهم خمسة وعشرين جنيه');
      expect(say([200, 50, 5]), 'قدامك ورقة بميتين وورقة بخمسين وورقة بخمسة، مجموعهم ميتين وخمسة وخمسين جنيه');
    });

    test('الترتيب من الأكبر للأصغر حتى لو القيم جت متلخبطة', () {
      expect(say([10, 50, 10]), 'قدامك ورقة بخمسين وورقتين بعشرة، مجموعهم سبعين جنيه');
    });

    test('مفيش ورق: «مش شايف فلوس قدامي»', () {
      expect(moneyPhrase(s, const MoneySpeech.nothing()), 'مش شايف فلوس قدامي');
      expect(say([]), 'مش شايف فلوس قدامي');
    });
  });

  group('«مش متأكد»', () {
    test('ورقة لوحدها', () {
      expect(moneyPhrase(s, const MoneySpeech.unsureCloser()), s.moneyUnsureCloser);
      expect(moneyPhrase(s, const MoneySpeech.unsureTip()), s.moneyUnsureTip);
    });

    test('وفيه ورقة تانية اتقالت: الجملة بتقول إنها الورقة التانية', () {
      expect(
        moneyPhrase(s, const MoneySpeech.unsureCloser(otherBill: true)),
        'فيه ورقة تانية مش متأكد منها، قرّبها لوحدها',
      );
      expect(moneyPhrase(s, const MoneySpeech.unsureTip(otherBill: true)), contains('ورقة تانية'));
    });
  });

  group('عدد الورق', () {
    test('ورقة، ورقتين، تلات ورقات… عشر ورقات، حداشر ورقة', () {
      expect(
        [for (var n = 1; n <= 12; n++) billsWord(s, n)],
        [
          'ورقة',
          'ورقتين',
          'تلات ورقات',
          'أربع ورقات',
          'خمس ورقات',
          'ست ورقات',
          'سبع ورقات',
          'تمن ورقات',
          'تسع ورقات',
          'عشر ورقات',
          'حداشر ورقة',
          'اتناشر ورقة',
        ],
      );
    });
  });

  group('الأرقام بالمصري', () {
    final cases = {
      0: 'صفر',
      5: 'خمسة',
      10: 'عشرة',
      15: 'خمستاشر',
      20: 'عشرين',
      25: 'خمسة وعشرين',
      40: 'أربعين',
      95: 'خمسة وتسعين',
      100: 'مية',
      105: 'مية وخمسة',
      125: 'مية وخمسة وعشرين',
      250: 'ميتين وخمسين',
      300: 'تلتمية',
      415: 'ربعمية وخمستاشر',
      1000: 'ألف',
      1250: 'ألف وميتين وخمسين',
      2000: 'ألفين',
      2005: 'ألفين وخمسة',
      3000: 'تلات آلاف',
      10000: 'عشر آلاف',
      11000: 'حداشر ألف',
      150000: 'مية وخمسين ألف',
    };
    cases.forEach((n, words) {
      test('$n', () => expect(egyptianNumber(s, n), words));
    });

    test('كل مجموع ممكن لحد 5000 جنيه ليه كلام من غير أرقام', () {
      for (var n = 5; n <= 5000; n += 5) {
        expect(egyptianNumber(s, n), isNot(matches(RegExp(r'[0-9]'))), reason: '$n');
      }
    });
  });
}
