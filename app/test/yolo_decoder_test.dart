// فك نتيجة YOLO بأرقام مصنوعة: [4 + الفئات][anchors].
import 'dart:typed_data';

import 'package:ain/money/yolo_decoder.dart';
import 'package:flutter_test/flutter_test.dart';

/// بيبني نتيجة فيها [boxes]: كل واحد (cx, cy, w, h, [ثقة كل فئة]).
Float32List output(int classes, List<(double, double, double, double, List<double>)> boxes) {
  final n = boxes.length;
  final out = Float32List((4 + classes) * n);
  for (var a = 0; a < n; a++) {
    final (cx, cy, w, h, scores) = boxes[a];
    out[a] = cx;
    out[n + a] = cy;
    out[2 * n + a] = w;
    out[3 * n + a] = h;
    for (var c = 0; c < classes; c++) {
      out[(4 + c) * n + a] = scores[c];
    }
  }
  return out;
}

void main() {
  // الثقة متقرّبة لرقمين عشر (Float32).
  List<(int, double)> decode(Float32List out) => [
    for (final d in decodeYolo(out, classCount: 3, minConfidence: 0.4, nmsIou: 0.7))
      (d.classIndex, (d.confidence * 100).round() / 100),
  ];

  test('بياخد أعلى فئة لكل مربع', () {
    final out = output(3, [
      (100, 100, 50, 50, [0.1, 0.9, 0.3]),
    ]);
    expect(decode(out), [(1, 0.9)]);
  });

  test('بيرمي اللي تحت أقل ثقة', () {
    final out = output(3, [
      (100, 100, 50, 50, [0.1, 0.39, 0.3]),
    ]);
    expect(decode(out), isEmpty);
  });

  test('مربعين على نفس الورقة: بيفضل الأعلى بس، حتى لو فئة مختلفة', () {
    final out = output(3, [
      (100, 100, 50, 50, [0.8, 0, 0]),
      (102, 101, 50, 50, [0, 0.95, 0]),
    ]);
    expect(decode(out), [(1, 0.95)]);
  });

  test('ورقتين بعيد عن بعض: الاتنين بيفضلوا ومترتبين بالثقة', () {
    final out = output(3, [
      (100, 100, 50, 50, [0.8, 0, 0]),
      (400, 400, 50, 50, [0, 0, 0.95]),
    ]);
    expect(decode(out), [(2, 0.95), (0, 0.8)]);
  });

  test('الأرقام مقسومة على حجم الصورة (0 لـ 1) بتشتغل زي البكسل', () {
    final out = output(3, [
      (0.2, 0.2, 0.1, 0.1, [0.8, 0, 0]),
      (0.201, 0.2, 0.1, 0.1, [0.7, 0, 0]),
    ]);
    expect(decode(out), [(0, 0.8)]);
  });

  test('نتيجة فاضية', () {
    expect(decode(Float32List(0)), isEmpty);
  });

  test('بيرجّع مكان المربع (من cx, cy, w, h لأطراف)', () {
    final out = output(3, [
      (100, 200, 50, 80, [0.1, 0.9, 0.3]),
    ]);
    final box = decodeYolo(out, classCount: 3, minConfidence: 0.4, nmsIou: 0.7).single.box;
    expect([box.left, box.top, box.right, box.bottom], [75, 160, 125, 240]);
  });
}
