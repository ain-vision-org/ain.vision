import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import '../camera/camera_frame.dart';
import 'frame_quality.dart';

const ainOcrEndpoint = 'https://ain-vision.onrender.com/v1/ocr';

/// Convert one camera stream frame to JPEG in memory. Never capture a photo to
/// disk and never write image data to a log.
Uint8List frameToJpeg(CameraFrame f) {
  return img.encodeJpg(frameToImage(f), quality: 79);
}

img.Image frameToImage(CameraFrame f, {int maxSide = 1100}) {
  final rotated = f.rotation == 90 || f.rotation == 270;
  final width = rotated ? f.height : f.width;
  final height = rotated ? f.width : f.height;
  if (width < 2 || height < 2) throw const OcrFailure('invalid_frame');
  final scale = (maxSide / (width > height ? width : height)).clamp(0.0, 1.0);
  final outW = (width * scale).round().clamp(1, maxSide);
  final outH = (height * scale).round().clamp(1, maxSide);
  final image = img.Image(width: outW, height: outH);
  for (var y = 0; y < outH; y++) {
    final ry = (y * height ~/ outH).clamp(0, height - 1);
    for (var x = 0; x < outW; x++) {
      final rx = (x * width ~/ outW).clamp(0, width - 1);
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
      final uv = (sy >> 1) * f.uvRowStride + (sx >> 1) * f.uvPixelStride;
      final u = f.u[uv] - 128, v = f.v[uv] - 128;
      image.setPixelRgb(
        x, y,
        (yy + 1.402 * v).round().clamp(0, 255),
        (yy - 0.344136 * u - 0.714136 * v).round().clamp(0, 255),
        (yy + 1.772 * u).round().clamp(0, 255),
      );
    }
  }
  return image;
}

class OcrFailure implements Exception {
  const OcrFailure(this.message, {this.frameProblem});
  final String message;
  final FrameProblem? frameProblem;
}

abstract class OcrReader {
  Future<String> read(CameraFrame frame);
  void dispose();
}

class RenderOcrReader implements OcrReader {
  RenderOcrReader({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  bool _closed = false;

  @override
  void dispose() {
    _closed = true;
    _client.close();
  }

  @override
  Future<String> read(CameraFrame frame) async {
    final check = FrameQuality(await QualitySettings.load());
    if (_closed) throw const OcrFailure('canceled');
    final problem = check.check(frame);
    if (problem != null) throw OcrFailure('frame_quality', frameProblem: problem);
    final jpeg = await compute(frameToJpeg, frame);
    if (_closed) throw const OcrFailure('canceled');
    if (jpeg.length > 2 * 1024 * 1024) {
      throw const OcrFailure('large_image');
    }
    try {
      final request = http.Request('POST', Uri.parse(ainOcrEndpoint))
        ..followRedirects = false
        ..headers['content-type'] = 'image/jpeg'
        ..headers['x-ain-consent'] = 'yes'
        ..bodyBytes = jpeg;
      final response = await _client.send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 70));
      if (response.statusCode != 200) {
        throw const OcrFailure('service_unavailable');
      }
      final result = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      return (result['text'] as String).trim();
    } on OcrFailure {
      rethrow;
    } catch (_) {
      throw const OcrFailure('network_unavailable');
    }
  }
}
