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
    required this.averageFrames,
    required this.matchIou,
    required this.flipAreaRatio,
    required this.flipMissedFrames,
    required this.repeatCooldown,
    required this.sceneSettle,
    required this.threads,
    required this.gpu,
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

  /// الورقة مااتشافتش المدة دي ← تتنسى (لو رجعت = ورقة جديدة).
  final Duration goneAfter;

  /// الحكم على كل ورقة من متوسط آخر العدد ده من اللقطات (T11a).
  final int averageFrames;

  /// أقل تداخل (IoU) عشان المربع يتوصّل بورقة كانت موجودة.
  final double matchIou;

  /// مربع الورقة صغر لأقل من النسبة دي من حجمه ← اتقلبت أو اتشالت (اتقدّمت تاني).
  final double flipAreaRatio;

  /// الورقة مااتشافتش العدد ده من اللقطات ورا بعض ورجعت ← اتقدّمت تاني (اتقلبت أو اتشالت).
  /// بالعدد مش بالوقت، عشان لقطة واحدة الموديل فوّتها ماتتحسبش قلبة مهما كان الموبايل بطيء.
  final int flipMissedFrames;

  /// نفس المشهد بالظبط مايتقالش تاني قبل المدة دي.
  final Duration repeatCooldown;

  /// أقصى استنى للورق اللي لسه بيتجمّعله لقطات قبل ما يقول المشهد.
  final Duration sceneSettle;

  /// عدد threads الموديل على الـ CPU.
  final int threads;

  /// يجرّب GPU الأول (ويرجع CPU لو فشل).
  final bool gpu;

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
    final tracking = json['tracking'] as Map<String, dynamic>;
    final runtime = json['runtime'] as Map<String, dynamic>;
    Duration seconds(String key) => Duration(milliseconds: ((time[key] as num) * 1000).round());
    final settings = MoneySettings(
      high: (t['high'] as num).toDouble(),
      low: (t['low'] as num).toDouble(),
      noise: (t['noise'] as num).toDouble(),
      goneAfter: seconds('gone_after'),
      averageFrames: tracking['average_frames'] as int,
      matchIou: (tracking['match_iou'] as num).toDouble(),
      flipAreaRatio: (tracking['flip_area_ratio'] as num).toDouble(),
      flipMissedFrames: tracking['flip_missed_frames'] as int,
      repeatCooldown: seconds('repeat_cooldown'),
      sceneSettle: seconds('scene_settle'),
      threads: runtime['threads'] as int,
      gpu: runtime['gpu'] as bool,
      unsureHold: seconds('unsure_hold'),
      unsureRepeat: seconds('unsure_repeat'),
      modelAsset: model['asset'] as String,
      inputSize: model['input_size'] as int,
      nmsIou: (model['nms_iou'] as num).toDouble(),
      classes: [for (final c in model['classes'] as List) MoneyClass(c['id'] as String, c['value'] as int?)],
    );
    if (!(settings.noise < settings.low && settings.low < settings.high && settings.high <= 1)) {
      throw const FormatException('money.json: لازم noise < low < high <= 1');
    }
    if (settings.averageFrames < 1 || settings.threads < 1 || settings.flipMissedFrames < 1) {
      throw const FormatException('money.json: average_frames وflip_missed_frames وthreads لازم 1 أو أكتر');
    }
    return settings;
  }

  static Future<MoneySettings> load([AssetBundle? bundle]) async {
    final text = await (bundle ?? rootBundle).loadString(asset);
    return MoneySettings.fromJson(jsonDecode(text) as Map<String, dynamic>);
  }
}
