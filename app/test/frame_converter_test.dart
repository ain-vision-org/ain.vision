// تحويل لقطة YUV420 لمدخل الموديل (NCHW، من 0 لـ 1، بحواف رمادي).
import 'dart:typed_data';

import 'package:ain/camera/camera_frame.dart';
import 'package:ain/money/frame_converter.dart';
import 'package:ain/money/money_logic.dart';
import 'package:flutter_test/flutter_test.dart';

/// لقطة [w]×[h] كل بكسل فيها لونه من [luma] (من غير ألوان: u = v = 128).
CameraFrame grayFrame(int w, int h, int Function(int x, int y) luma, {int rotation = 0}) {
  final y = Uint8List(w * h);
  for (var j = 0; j < h; j++) {
    for (var i = 0; i < w; i++) {
      y[j * w + i] = luma(i, j);
    }
  }
  final uv = Uint8List((w ~/ 2) * (h ~/ 2))..fillRange(0, (w ~/ 2) * (h ~/ 2), 128);
  return CameraFrame(
    width: w,
    height: h,
    y: y,
    u: uv,
    v: Uint8List.fromList(uv),
    yRowStride: w,
    uvRowStride: w ~/ 2,
    uvPixelStride: 1,
    rotation: rotation,
  );
}

void main() {
  const size = 8;
  double red(Float32List out, int x, int y) => out[y * size + x];

  test('المقاس 3×size×size، والأبيض = 1', () {
    final out = frameToInput(grayFrame(8, 8, (_, _) => 255), size);
    expect(out.length, 3 * size * size);
    expect(out.every((v) => (v - 1).abs() < 1e-6), isTrue);
  });

  test('صورة عريضة: حواف رمادي (114) فوق وتحت، من غير مط', () {
    final out = frameToInput(grayFrame(8, 4, (_, _) => 0), size);
    expect(red(out, 0, 0), closeTo(114 / 255, 1e-6)); // حافة فوق
    expect(red(out, 0, 7), closeTo(114 / 255, 1e-6)); // حافة تحت
    expect(red(out, 0, 3), 0); // الصورة نفسها في النص
  });

  test('اللف 90 درجة: الشمال فوق في اللقطة بيبقى اليمين فوق في المعدولة', () {
    // اللقطة: العمود الشمال أبيض والباقي أسود.
    final frame = grayFrame(8, 8, (x, _) => x == 0 ? 255 : 0, rotation: 90);
    final out = frameToInput(frame, size);
    // بعد اللف مع عقارب الساعة: العمود الشمال بيبقى الصف اللي فوق.
    for (var x = 0; x < size; x++) {
      expect(red(out, x, 0), 1.0, reason: 'x=$x');
    }
    expect(red(out, 0, 1), 0);
  });

  test('اللف 180 درجة: البكسل اللي فوق على الشمال بيروح تحت على اليمين', () {
    final frame = grayFrame(8, 8, (x, y) => x == 0 && y == 0 ? 255 : 0, rotation: 180);
    final out = frameToInput(frame, size);
    expect(red(out, 7, 7), 1.0);
    expect(red(out, 0, 0), 0);
  });

  test('اللف 270 درجة: العمود الشمال بيبقى الصف اللي تحت', () {
    final frame = grayFrame(8, 8, (x, _) => x == 0 ? 255 : 0, rotation: 270);
    final out = frameToInput(frame, size);
    for (var x = 0; x < size; x++) {
      expect(red(out, x, 7), 1.0, reason: 'x=$x');
    }
  });

  test('الألوان: أحمر صافي في YUV بيطلع أحمر', () {
    // أحمر تقريبًا: Y=76, U=85, V=255
    final y = Uint8List(4)..fillRange(0, 4, 76);
    final frame = CameraFrame(
      width: 2,
      height: 2,
      y: y,
      u: Uint8List.fromList([85]),
      v: Uint8List.fromList([255]),
      yRowStride: 2,
      uvRowStride: 1,
      uvPixelStride: 1,
      rotation: 0,
    );
    final out = frameToInput(frame, 2);
    expect(out[0], greaterThan(0.95)); // R
    expect(out[4], lessThan(0.05)); // G
    expect(out[8], lessThan(0.05)); // B
  });

  group('مكان المربع من الموديل للقطة (شاشة التشخيص والمتابعة)', () {
    // لقطة 640×480 من غير لف: الموديل شايفها 640×480 جوه 640×640، وحواف 80 فوق وتحت.
    test('أرقام من 0 لـ 1 (زي TFLite): الحواف بتتشال', () {
      final box = modelBoxToFrame(
        const Box(0, 80 / 640, 1, 560 / 640),
        width: 640,
        height: 480,
        rotation: 0,
        size: 640,
      );
      expect([box.left, box.top, box.right, box.bottom], [0, 0, 1, 1]);
    });

    test('أرقام بالبكسل: نفس النتيجة', () {
      final box = modelBoxToFrame(const Box(160, 240, 480, 400), width: 640, height: 480, rotation: 0, size: 640);
      expect([box.left, box.top, box.right, box.bottom], [0.25, 1 / 3, 0.75, 2 / 3]);
    });

    test('لقطة ملفوفة 90: الحواف على الجنب', () {
      // معدولة: 480×640، فالحواف 80 شمال ويمين.
      final box = modelBoxToFrame(
        const Box(80 / 640, 0, 560 / 640, 0.5),
        width: 640,
        height: 480,
        rotation: 90,
        size: 640,
      );
      expect([box.left, box.top, box.right, box.bottom], [0, 0, 1, 0.5]);
    });

    test('مربع طالع برّه الصورة: بيتقص على الأطراف', () {
      final box = modelBoxToFrame(const Box(0, 0, 1, 1), width: 640, height: 480, rotation: 0, size: 640);
      expect([box.top, box.bottom], [0, 1]);
    });
  });
}
