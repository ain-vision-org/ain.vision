import 'dart:typed_data';

import 'money_logic.dart';

/// بيفك نتيجة YOLO: مصفوفة [4 + عدد الفئات][anchors] (cx, cy, w, h، وبعدهم ثقة كل فئة).
/// لكل anchor بياخد أعلى فئة، ويرمي اللي تحت [minConfidence]، وبعدين بيشيل المربعات المكررة على
/// نفس الورقة (NMS من غير ما يفرّق بين الفئات، زي التقييم في T06).
/// المربع زي ما الموديل طلّعه (في المربع اللي داخل الموديل)؛ [modelBoxToFrame] بيرجّعه للقطة.
List<Detection> decodeYolo(
  Float32List output, {
  required int classCount,
  required double minConfidence,
  required double nmsIou,
}) {
  final anchors = output.length ~/ (4 + classCount);
  final found = <_Box>[];
  for (var a = 0; a < anchors; a++) {
    var best = -1;
    var bestScore = 0.0;
    for (var c = 0; c < classCount; c++) {
      final score = output[(4 + c) * anchors + a];
      if (score > bestScore) {
        bestScore = score;
        best = c;
      }
    }
    if (best < 0 || bestScore < minConfidence) continue;
    final cx = output[a], cy = output[anchors + a];
    final w = output[2 * anchors + a], h = output[3 * anchors + a];
    found.add(_Box(best, bestScore, cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2));
  }

  found.sort((p, q) => q.score.compareTo(p.score));
  final kept = <_Box>[];
  for (final box in found) {
    if (kept.every((k) => k.iou(box) <= nmsIou)) kept.add(box);
  }
  return [for (final k in kept) Detection(k.cls, k.score, Box(k.x1, k.y1, k.x2, k.y2))];
}

class _Box {
  _Box(this.cls, this.score, this.x1, this.y1, this.x2, this.y2);

  final int cls;
  final double score;
  final double x1, y1, x2, y2;

  double get area => (x2 - x1) * (y2 - y1);

  double iou(_Box o) {
    final w = (x2 < o.x2 ? x2 : o.x2) - (x1 > o.x1 ? x1 : o.x1);
    final h = (y2 < o.y2 ? y2 : o.y2) - (y1 > o.y1 ? y1 : o.y1);
    if (w <= 0 || h <= 0) return 0;
    final inter = w * h;
    return inter / (area + o.area - inter);
  }
}
