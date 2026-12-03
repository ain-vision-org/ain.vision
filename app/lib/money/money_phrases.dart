import '../l10n/app_localizations.dart';
import 'money_logic.dart';

/// الجملة اللي بتتقال لكل نتيجة من منطق الفلوس. كل الكلمات من ملف الجمل.
String moneyPhrase(AppStrings s, MoneySpeech speech) {
  switch (speech.kind) {
    case MoneySpeechKind.count:
      final total = s.moneyCountTotal(egyptianNumber(s, speech.sessionTotal!));
      return speech.values.isEmpty
          ? total
          : s.moneyCountAdded(moneyPhrase(s, MoneySpeech.scene(speech.values)), total, s.moneyCountClear);
    case MoneySpeechKind.countReady:
      return s.moneyCountReady;
    case MoneySpeechKind.unsureCloser:
      return speech.otherBill ? s.moneyUnsureOtherCloser : s.moneyUnsureCloser;
    case MoneySpeechKind.unsureTip:
      return speech.otherBill ? s.moneyUnsureOtherTip : s.moneyUnsureTip;
    case MoneySpeechKind.nothing:
      return s.moneyNothing;
    case MoneySpeechKind.scene:
      if (speech.values.isEmpty) return s.moneyNothing;
      if (speech.values.length == 1) return oneBillPhrase(s, speech.values.single);
      // عدد كل قيمة، من الأكبر للأصغر: «ورقة بخمسين وورقتين بعشرين».
      final counts = <int, int>{};
      for (final v in speech.values) {
        counts[v] = (counts[v] ?? 0) + 1;
      }
      final values = counts.keys.toList()..sort((a, b) => b.compareTo(a));
      final groups = [for (final v in values) s.moneyGroup(billsWord(s, counts[v]!), egyptianNumber(s, v))];
      return s.moneyScene(groups.reduce((a, b) => s.andJoin(a, b)), egyptianNumber(s, speech.total));
  }
}

/// ورقة واحدة: «دي خمسين جنيه».
String oneBillPhrase(AppStrings s, int value) => switch (value) {
  5 => s.money5,
  10 => s.money10,
  20 => s.money20,
  50 => s.money50,
  100 => s.money100,
  200 => s.money200,
  _ => throw ArgumentError('مفيش جملة للفئة $value'),
};

/// «ورقة»، «ورقتين»، «تلات ورقات»، «حداشر ورقة».
String billsWord(AppStrings s, int count) {
  if (count == 1) return s.billOne;
  if (count == 2) return s.billTwo;
  if (count <= 10) return s.billsFew(_countWord(s, count));
  return s.billsMany(egyptianNumber(s, count));
}

/// الرقم بالكلام بالمصري: «أربعين»، «مية وخمسة وعشرين»، «ألف وميتين». لحد 999999، وبعدها أرقام.
String egyptianNumber(AppStrings s, int n) {
  if (n < 0 || n >= 1000000) return '$n';
  if (n < 1000) return n == 0 ? s.num0 : _below1000(s, n);
  final thousands = n ~/ 1000, rest = n % 1000;
  final String head;
  if (thousands == 1) {
    head = s.numThousand;
  } else if (thousands == 2) {
    head = s.numTwoThousand;
  } else if (thousands <= 10) {
    head = s.numThousandsFew(_countWord(s, thousands));
  } else {
    head = s.numThousandsMany(_below1000(s, thousands));
  }
  return rest == 0 ? head : s.andJoin(head, _below1000(s, rest));
}

String _below1000(AppStrings s, int n) {
  final hundreds = n ~/ 100, rest = n % 100;
  if (hundreds == 0) return _below100(s, rest);
  final head = _word(s, hundreds * 100);
  return rest == 0 ? head : s.andJoin(head, _below100(s, rest));
}

String _below100(AppStrings s, int n) {
  if (n < 20 || n % 10 == 0) return _word(s, n);
  // «خمسة وعشرين»: الآحاد الأول.
  return s.andJoin(_word(s, n % 10), _word(s, n - n % 10));
}

/// العدد قبل «ورقات» أو «آلاف»: «تلات»، «أربع»… (من 3 لـ 10).
String _countWord(AppStrings s, int n) => switch (n) {
  3 => s.count3,
  4 => s.count4,
  5 => s.count5,
  6 => s.count6,
  7 => s.count7,
  8 => s.count8,
  9 => s.count9,
  10 => s.count10,
  _ => throw ArgumentError(n),
};

String _word(AppStrings s, int n) => switch (n) {
  0 => s.num0,
  1 => s.num1,
  2 => s.num2,
  3 => s.num3,
  4 => s.num4,
  5 => s.num5,
  6 => s.num6,
  7 => s.num7,
  8 => s.num8,
  9 => s.num9,
  10 => s.num10,
  11 => s.num11,
  12 => s.num12,
  13 => s.num13,
  14 => s.num14,
  15 => s.num15,
  16 => s.num16,
  17 => s.num17,
  18 => s.num18,
  19 => s.num19,
  20 => s.num20,
  30 => s.num30,
  40 => s.num40,
  50 => s.num50,
  60 => s.num60,
  70 => s.num70,
  80 => s.num80,
  90 => s.num90,
  100 => s.num100,
  200 => s.num200,
  300 => s.num300,
  400 => s.num400,
  500 => s.num500,
  600 => s.num600,
  700 => s.num700,
  800 => s.num800,
  900 => s.num900,
  _ => throw ArgumentError(n),
};
