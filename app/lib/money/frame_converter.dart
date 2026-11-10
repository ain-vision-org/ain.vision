import 'dart:typed_data';

import '../camera/camera_frame.dart';
import 'money_logic.dart';

/// بيحوّل لقطة الكاميرا (YUV420) للي الموديل عايزه: مربع size×size، ألوان RGB من 0 لـ 1،
/// بالترتيب [قناة][صف][عمود] (NCHW، زي ما YOLO اتصدّر في T06).
///
/// زي تجهيز YOLO وقت التدريب: الصورة بتتلف لحد ما تتعدل، وبتصغر من غير ما تتمط،
/// والباقي بيتملى رمادي (114). التصغير بأقرب بكسل عشان يبقى سريع.
Float32List frameToInput(CameraFrame f, int size) {
  final out = Float32List(3 * size * size)..fillRange(0, 3 * size * size, 114 / 255);
  final turned = f.rotation == 90 || f.rotation == 270;
  final w = turned ? f.height : f.width; // مقاس الصورة بعد اللف
  final h = turned ? f.width : f.height;
  final scale = size / (w > h ? w : h);
  final newW = (w * scale).round();
  final newH = (h * scale).round();
  final padX = (size - newW) ~/ 2;
  final padY = (size - newH) ~/ 2;
  final plane = size * size;

  for (var oy = 0; oy < newH; oy++) {
    final ry = (oy / scale).floor().clamp(0, h - 1);
    for (var ox = 0; ox < newW; ox++) {
      final rx = (ox / scale).floor().clamp(0, w - 1);
      // البكسل ده في الصورة المعدولة جاي منين في اللقطة الأصلية.
      final int sx, sy;
      switch (f.rotation) {
        case 90:
          sx = ry;
          sy = f.height - 1 - rx;
        case 180:
          sx = f.width - 1 - rx;
          sy = f.height - 1 - ry;
        case 270:
          sx = f.width - 1 - ry;
          sy = rx;
        default:
          sx = rx;
          sy = ry;
      }
      final yy = f.y[sy * f.yRowStride + sx];
      final uvIndex = (sy >> 1) * f.uvRowStride + (sx >> 1) * f.uvPixelStride;
      final u = f.u[uvIndex] - 128;
      final v = f.v[uvIndex] - 128;
      final i = (oy + padY) * size + ox + padX;
      out[i] = (yy + 1.402 * v).clamp(0, 255) / 255;
      out[plane + i] = (yy - 0.344136 * u - 0.714136 * v).clamp(0, 255) / 255;
      out[2 * plane + i] = (yy + 1.772 * u).clamp(0, 255) / 255;
    }
  }
  return out;
}

/// بيرجّع مربع من الموديل (في المربع size×size اللي فيه حواف رمادي) لمكانه في اللقطة المعدولة،
/// من 0 لـ 1. موديل YOLO المصدّر TFLite بيطلّع أرقام من 0 لـ 1؛ لو طلّع بكسلات (أكبر من 1.5) بنقسم على size.
Box modelBoxToFrame(Box raw, {required int width, required int height, required int rotation, required int size}) {
  final turned = rotation == 90 || rotation == 270;
  final w = turned ? height : width;
  final h = turned ? width : height;
  final scale = size / (w > h ? w : h);
  final newW = (w * scale).round();
  final newH = (h * scale).round();
  final padX = (size - newW) ~/ 2;
  final padY = (size - newH) ~/ 2;
  final unit = raw.right > 1.5 || raw.bottom > 1.5 ? 1.0 : size.toDouble();
  double x(double v) => ((v * unit - padX) / newW).clamp(0.0, 1.0);
  double y(double v) => ((v * unit - padY) / newH).clamp(0.0, 1.0);
  return Box(x(raw.left), y(raw.top), x(raw.right), y(raw.bottom));
}
