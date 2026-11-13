// T12: فحص جودة اللقطة بلقطات عينة لكل حالة (ضلمة، متغطية، مهزوزة، مقصوصة، كويسة).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ain/camera/camera_frame.dart';
import 'package:ain/money/money_logic.dart' show Box;
import 'package:ain/vision/frame_quality.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart' show s;

/// لقطة عينة 320×240: [luma] بيدّي الإضاءة لكل نقطة.
CameraFrame sample(int Function(int x, int y) luma, {int width = 320, int height = 240}) {
  final y = Uint8List(width * height);
  for (var j = 0; j < height; j++) {
    for (var i = 0; i < width; i++) {
      y[j * width + i] = luma(i, j).clamp(0, 255).toInt();
    }
  }
  return CameraFrame(
    width: width,
    height: height,
    y: y,
    u: Uint8List(width * height ~/ 4),
    v: Uint8List(width * height ~/ 4),
    yRowStride: width,
    uvRowStride: width ~/ 2,
    uvPixelStride: 1,
    rotation: 0,
  );
}

/// تفاصيل كتير وواضحة (زي ورقة فلوس أو كلام مطبوع): مربعات 6 بكسل.
int sharp(int x, int y, {int low = 60, int high = 200}) => ((x ~/ 6) + (y ~/ 6)).isEven ? low : high;

/// نفس التفاصيل بس ممسوحة (مهزوزة): تدرّج ناعم.
int blurry(int x, int y) => (130 + 40 * math.sin(x / 40) * math.cos(y / 40)).round();

void main() {
  final settings = QualitySettings.fromJson(
    jsonDecode(File('assets/config/quality.json').readAsStringSync()) as Map<String, dynamic>,
  );
  final q = FrameQuality(settings);

  test('لقطة كويسة: مفيش مشكلة', () {
    expect(q.check(sample(sharp)), isNull);
  });

  test('الكاميرا متغطية: سودا ولون واحد', () {
    expect(q.check(sample((x, y) => 4 + (x + y) % 3)), FrameProblem.covered);
  });

  test('ضلمة: فيه تفاصيل بس النور ضعيف', () {
    expect(q.check(sample((x, y) => sharp(x, y, low: 5, high: 50))), FrameProblem.dark);
  });

  test('مهزوزة: النور كويس بس مفيش تفاصيل واضحة', () {
    expect(q.check(sample(blurry)), FrameProblem.blurry);
  });

  test('مقصوصة: يتحرك ناحية الطرف، ولو من الناحيتين يبعد', () {
    final frame = sample(sharp);
    expect(q.check(frame, subject: const Box(0, 0.3, 0.5, 0.7)), FrameProblem.moveLeft);
    expect(q.check(frame, subject: const Box(0.5, 0.3, 1, 0.7)), FrameProblem.moveRight);
    expect(q.check(frame, subject: const Box(0.3, 0, 0.7, 0.5)), FrameProblem.moveUp);
    expect(q.check(frame, subject: const Box(0.3, 0.5, 0.7, 1)), FrameProblem.moveDown);
    expect(q.check(frame, subject: const Box(0, 0.2, 1, 0.8)), FrameProblem.moveBack);
    expect(q.check(frame, subject: const Box(0.2, 0.2, 0.8, 0.8)), isNull);
  });

  test('الإضاءة أهم من المكان: لقطة ضلمة مقصوصة بتقول «النور ضعيف»', () {
    final frame = sample((x, y) => sharp(x, y, low: 5, high: 50));
    expect(q.check(frame, subject: const Box(0, 0.3, 0.5, 0.7)), FrameProblem.dark);
  });

  test('لقطة بـ rowStride أكبر من العرض (زي الموبايل) بتتقرا صح', () {
    const w = 320, h = 240, stride = 384;
    final y = Uint8List(stride * h);
    for (var j = 0; j < h; j++) {
      for (var i = 0; i < stride; i++) {
        y[j * stride + i] = i < w ? sharp(i, j) : 0;
      }
    }
    final frame = CameraFrame(
      width: w,
      height: h,
      y: y,
      u: Uint8List(1),
      v: Uint8List(1),
      yRowStride: stride,
      uvRowStride: 1,
      uvPixelStride: 1,
      rotation: 0,
    );
    expect(q.check(frame), isNull);
  });

  test('كل مشكلة ليها جملة من ملف الجمل', () {
    for (final p in FrameProblem.values) {
      expect(qualityPhrase(s, p), isNotEmpty);
    }
    expect(qualityPhrase(s, FrameProblem.dark), s.qualityDark);
  });

  test('الملف متسجّل في pubspec.yaml عشان يدخل في الـ APK', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('assets/config/quality.json'));
  });
}
