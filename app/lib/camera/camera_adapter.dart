import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

/// نتيجة فتح الكاميرا.
enum CameraOpenResult { opened, noCamera, failed }

/// محوّل الكاميرا: **عرض بس**. ممنوع التقاط أو حفظ أي صورة (CLAUDE.md «ممنوع»).
/// الاختبار test/no_image_saving_test.dart بيتأكد إن مفيش التقاط أو كتابة صور في lib/.
abstract class CameraAdapter {
  Future<CameraOpenResult> open();

  /// العرض الحي للكاميرا. بيتنادى بس بعد ما open ترجع opened.
  Widget buildPreview();

  Future<void> close();
}

class PluginCameraAdapter implements CameraAdapter {
  CameraController? _controller;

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
      final controller = CameraController(back, ResolutionPreset.high, enableAudio: false);
      _controller = controller;
      await controller.initialize();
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

  @override
  Future<void> close() async {
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }
}
