// تحويل لقطة YUV420 لمدخل الموديل (NCHW، من 0 لـ 1، بحواف رمادي).
import 'dart:typed_data';

import 'package:ain/camera/camera_frame.dart';
import 'package:ain/money/frame_converter.dart';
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
}
