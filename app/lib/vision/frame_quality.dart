import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../camera/camera_frame.dart';
import '../l10n/app_localizations.dart';
import '../money/money_logic.dart' show Box;

/// مشكلة في اللقطة (UC-13، 11-edge-cases). بالترتيب من الأهم.
enum FrameProblem { covered, dark, blurry, moveLeft, moveRight, moveUp, moveDown, moveBack }

/// الحدود من assets/config/quality.json (مفيش أرقام متفرقة في الكود).
class QualitySettings {
  const QualitySettings({
    required this.coveredMean,
    required this.coveredStd,
    required this.darkMean,
    required this.blurVariance,
    required this.cutMargin,
    required this.sampleSize,
  });

  final double coveredMean;
  final double coveredStd;
  final double darkMean;
  final double blurVariance;
  final double cutMargin;

  /// اللقطة بتتصغّر لحوالي ده (أطول ضلع) قبل الحساب، عشان يبقى سريع على الموبايل.
  final int sampleSize;

  static const asset = 'assets/config/quality.json';

  factory QualitySettings.fromJson(Map<String, dynamic> json) {
    double n(String key) => (json[key] as num).toDouble();
    return QualitySettings(
      coveredMean: n('covered_mean'),
      coveredStd: n('covered_std'),
      darkMean: n('dark_mean'),
      blurVariance: n('blur_variance'),
      cutMargin: n('cut_margin'),
      sampleSize: json['sample_size'] as int,
    );
  }

  static Future<QualitySettings> load() async =>
      QualitySettings.fromJson(jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>);
}

/// أرقام الإضاءة والوضوح للقطة (للاختبارات وشاشة التشخيص).
class FrameStats {
  const FrameStats({required this.mean, required this.std, required this.sharpness});

  /// متوسط الإضاءة (0–255).
  final double mean;

  /// الاختلاف في الإضاءة: قليل جدًا = لون واحد (الكاميرا متغطية).
  final double std;

  /// تباين الـ Laplacian: قليل = مهزوزة أو مش واضحة.
  final double sharpness;
}

/// فحص جودة اللقطة على الموبايل ومن غير نت (T12). بيستخدم الإضاءة (Y) بس، في الذاكرة بس.
/// بيتنادى قبل أي إرسال لـ Gemini (UC-13، T19 وT21).
class FrameQuality {
  const FrameQuality(this.settings);

  final QualitySettings settings;

  FrameStats stats(CameraFrame f) {
    final step = math.max(1, math.max(f.width, f.height) ~/ settings.sampleSize);
    final w = f.width ~/ step, h = f.height ~/ step;
    if (w < 3 || h < 3) return const FrameStats(mean: 0, std: 0, sharpness: 0);
    final px = List<double>.filled(w * h, 0);
    var sum = 0.0;
    for (var y = 0; y < h; y++) {
      final row = y * step * f.yRowStride;
      for (var x = 0; x < w; x++) {
        final v = f.y[row + x * step].toDouble();
        px[y * w + x] = v;
        sum += v;
      }
    }
    final mean = sum / px.length;
    var sq = 0.0;
    for (final v in px) {
      sq += (v - mean) * (v - mean);
    }
    final std = math.sqrt(sq / px.length);

    // Laplacian (4 جيران) وتباينه.
    var lapSum = 0.0, lapSq = 0.0, count = 0;
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final lap = px[i - 1] + px[i + 1] + px[i - w] + px[i + w] - 4 * px[i];
        lapSum += lap;
        lapSq += lap * lap;
        count++;
      }
    }
    final lapMean = lapSum / count;
    return FrameStats(mean: mean, std: std, sharpness: lapSq / count - lapMean * lapMean);
  }

  /// أهم مشكلة في اللقطة، أو null لو كويسة. [subject]: مكان الحاجة المهمة لو معروف
  /// (من 0 لـ 1، اللقطة معدولة)، عشان «مقصوصة».
  FrameProblem? check(CameraFrame frame, {Box? subject}) {
    final st = stats(frame);
    if (st.mean < settings.coveredMean && st.std < settings.coveredStd) return FrameProblem.covered;
    if (st.mean < settings.darkMean) return FrameProblem.dark;
    if (st.sharpness < settings.blurVariance) return FrameProblem.blurry;
    return subject == null ? null : cut(subject);
  }

  /// الحاجة لازقة في طرف اللقطة: يتحرك ناحيتها. لو لازقة من الناحيتين: يبعد.
  FrameProblem? cut(Box b) {
    final m = settings.cutMargin;
    final left = b.left <= m, right = b.right >= 1 - m, top = b.top <= m, bottom = b.bottom >= 1 - m;
    if ((left && right) || (top && bottom)) return FrameProblem.moveBack;
    if (left) return FrameProblem.moveLeft;
    if (right) return FrameProblem.moveRight;
    if (top) return FrameProblem.moveUp;
    if (bottom) return FrameProblem.moveDown;
    return null;
  }
}

/// الجملة اللي بتتقال لكل مشكلة (من ملف الجمل، وبالجمل المحفوظة في T09).
String qualityPhrase(AppStrings s, FrameProblem p) => switch (p) {
  FrameProblem.covered => s.qualityCovered,
  FrameProblem.dark => s.qualityDark,
  FrameProblem.blurry => s.qualityBlurry,
  FrameProblem.moveLeft => s.qualityMoveLeft,
  FrameProblem.moveRight => s.qualityMoveRight,
  FrameProblem.moveUp => s.qualityMoveUp,
  FrameProblem.moveDown => s.qualityMoveDown,
  FrameProblem.moveBack => s.qualityMoveBack,
};
