import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:object_detection/object_detection.dart' hide CameraFrame;

import '../camera/camera_frame.dart';
import 'frame_ocr.dart' show frameToJpeg;

/// Uses the MediaPipe EfficientDet-Lite0 model bundled by object_detection.
/// It recognizes a fixed COCO vocabulary, not hazards, paths, or human identity.
class LocalObjectReader {
  ObjectDetector? _model;
  Map<String, String>? _arabic;
  bool _disposed = false;

  Future<List<String>> identify(CameraFrame frame) async {
    if (_disposed) return const [];
    _arabic ??= (jsonDecode(await rootBundle.loadString(
      'assets/config/coco_ar.json',
    )) as Map<String, dynamic>).map((k, v) => MapEntry(k, v as String));

    final model = _model ??= await ObjectDetector.create();
    if (_disposed) return const [];

    final jpg = await compute(frameToJpeg, frame);
    final found = await model.detect(
      jpg,
      options: const ObjectDetectorOptions(
        scoreThreshold: 0.55,
        maxResults: 5,
      ),
    );
    final translated = <String>[];
    for (final detection in found) {
      final name = detection.categoryName.toLowerCase().trim();
      final word = _arabic![name];
      if (word == null || translated.contains(word)) continue;
      translated.add(word);
      if (translated.length >= 3) break;
    }
    return translated;
  }

  Future<void> dispose() async {
    _disposed = true;
    final model = _model;
    _model = null;
    if (model != null) await model.dispose();
  }
}
