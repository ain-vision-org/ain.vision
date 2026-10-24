import 'dart:convert';

import 'package:flutter/services.dart';

/// فئة من فئات الموديل. [value] = null معناها الفئة بتتجاهل (زي not_egp في T07).
class MoneyClass {
  const MoneyClass(this.id, this.value);

  final String id;
  final int? value;
}

/// إعدادات منطق الفلوس من assets/config/money.json (الملف الوحيد اللي فيه الأرقام دي).
class MoneySettings {
  const MoneySettings({
    required this.high,
    required this.low,
    required this.noise,
    required this.goneAfter,
    required this.unsureHold,
    required this.unsureRepeat,
    required this.modelAsset,
    required this.inputSize,
    required this.nmsIou,
    required this.classes,
  });

  static const asset = 'assets/config/money.json';

  /// أعلى منه: يقول الفئة.
  final double high;

  /// بينه وبين [high]: «مش متأكد، قرّب الورقة».
  final double low;

  /// بينه وبين [low]: «مش متأكد» + نصيحة. تحته: يسكت.
  final double noise;

  /// الورقة اختفت المدة دي ← لو ظهرت تاني تتقال تاني.
  final Duration goneAfter;

  /// لازم يفضل مش متأكد المدة دي قبل ما يقول «مش متأكد».
  final Duration unsureHold;

  /// أقل مدة بين كل «مش متأكد» والتانية.
  final Duration unsureRepeat;

  final String modelAsset;
  final int inputSize;
  final double nmsIou;
  final List<MoneyClass> classes;

  factory MoneySettings.fromJson(Map<String, dynamic> json) {
    final t = json['thresholds'] as Map<String, dynamic>;
    final time = json['timing'] as Map<String, dynamic>;
    final model = json['model'] as Map<String, dynamic>;
    Duration seconds(String key) => Duration(milliseconds: ((time[key] as num) * 1000).round());
    final settings = MoneySettings(
      high: (t['high'] as num).toDouble(),
      low: (t['low'] as num).toDouble(),
      noise: (t['noise'] as num).toDouble(),
      goneAfter: seconds('gone_after'),
      unsureHold: seconds('unsure_hold'),
      unsureRepeat: seconds('unsure_repeat'),
      modelAsset: model['asset'] as String,
      inputSize: model['input_size'] as int,
      nmsIou: (model['nms_iou'] as num).toDouble(),
      classes: [
        for (final c in model['classes'] as List)
          MoneyClass(c['id'] as String, c['value'] as int?),
      ],
    );
    if (!(settings.noise < settings.low && settings.low < settings.high && settings.high <= 1)) {
      throw const FormatException('money.json: لازم noise < low < high <= 1');
    }
    return settings;
  }

  static Future<MoneySettings> load([AssetBundle? bundle]) async {
    final text = await (bundle ?? rootBundle).loadString(asset);
    return MoneySettings.fromJson(jsonDecode(text) as Map<String, dynamic>);
  }
}
