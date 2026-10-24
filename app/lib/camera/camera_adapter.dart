import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

import 'camera_frame.dart';

/// نتيجة فتح الكاميرا.
enum CameraOpenResult { opened, noCamera, failed }

/// محوّل الكاميرا: **عرض بس**. ممنوع التقاط أو حفظ أي صورة (CLAUDE.md «ممنوع»).
/// الاختبار test/no_image_saving_test.dart بيتأكد إن مفيش التقاط أو كتابة صور في lib/.
abstract class CameraAdapter {
  /// لو موجود: اللقطات بتتبعتله (في الذاكرة بس) طول ما الكاميرا مفتوحة. بيتحط قبل open.
  void Function(CameraFrame frame)? onFrame;

  Future<CameraOpenResult> open();

  /// العرض الحي للكاميرا. بيتنادى بس بعد ما open ترجع opened.
  Widget buildPreview();

  Future<void> close();
}

class PluginCameraAdapter implements CameraAdapter {
  CameraController? _controller;

  @override
  void Function(CameraFrame frame)? onFrame;

  @override
  Future<CameraOpenResult> open() async {
    await close();
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) return CameraOpenResult.noCamera;
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      // من غير صوت: مش محتاجين المايك هنا.
      final controller = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      _controller = controller;
      await controller.initialize();
      if (onFrame != null) {
        await controller.startImageStream((image) {
          final frame = _toFrame(image, back.sensorOrientation);
          if (frame != null) onFrame?.call(frame);
        });
      }
      return CameraOpenResult.opened;
    } on CameraException {
      await close();
      return CameraOpenResult.failed;
    }
  }

  @override
  Widget buildPreview() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.expand();
    }
    return CameraPreview(controller);
  }

  /// من نوع مكتبة camera لنوع بتاعنا. null لو الصيغة مش YUV420 بـ 3 طبقات.
  static CameraFrame? _toFrame(CameraImage image, int rotation) {
    if (image.planes.length < 3) return null;
    final y = image.planes[0], u = image.planes[1], v = image.planes[2];
    return CameraFrame(
      width: image.width,
      height: image.height,
      y: y.bytes,
      u: u.bytes,
      v: v.bytes,
      yRowStride: y.bytesPerRow,
      uvRowStride: u.bytesPerRow,
      uvPixelStride: u.bytesPerPixel ?? 1,
      rotation: rotation,
    );
  }

  @override
  Future<void> close() async {
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }
}
