import 'dart:typed_data';

/// لقطة من الكاميرا بصيغة YUV420، **في الذاكرة بس** وعمرها ما بتتحفظ (CLAUDE.md «ممنوع»).
/// نوع بتاعنا مش بتاع مكتبة camera، عشان منطق الفلوس يتختبر من غير موبايل.
class CameraFrame {
  const CameraFrame({
    required this.width,
    required this.height,
    required this.y,
    required this.u,
    required this.v,
    required this.yRowStride,
    required this.uvRowStride,
    required this.uvPixelStride,
    required this.rotation,
  });

  final int width;
  final int height;
  final Uint8List y;
  final Uint8List u;
  final Uint8List v;
  final int yRowStride;
  final int uvRowStride;
  final int uvPixelStride;

  /// اللقطة لازم تلف كام درجة مع عقارب الساعة عشان تبقى معدولة (0 أو 90 أو 180 أو 270).
  final int rotation;
}
