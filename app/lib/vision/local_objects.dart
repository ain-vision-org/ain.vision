import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../camera/camera_frame.dart';
import 'frame_ocr.dart' show frameToImage;

const _modelAsset = 'assets/model/efficientdet-lite0.tflite';
const _modelSide = 320;

abstract class SceneReader {
  Future<List<String>> identify(CameraFrame frame);
}

/// EfficientDet-Lite0 recognizes a fixed vocabulary on the phone.
class LocalObjectReader implements SceneReader {
  const LocalObjectReader();

  // Keep one interpreter for the application, including across camera sessions.
  static final _interpreter = Interpreter.fromAsset(_modelAsset);
  static final _labels = _loadLabels();
  static bool _busy = false;

  static Future<List<String?>> _loadLabels() async {
    final classes = await rootBundle.loadString(
      'assets/model/efficientdet-labelmap.txt',
    );
    final translated = jsonDecode(
      await rootBundle.loadString('assets/config/coco_ar.json'),
    ) as Map<String, dynamic>;
    return [
      for (final name in classes.trimRight().split('\n'))
        translated[name.trim()] as String?,
    ];
  }

  @override
  Future<List<String>> identify(CameraFrame frame) async {
    if (_busy) throw StateError('object detector busy');
    _busy = true;
    try {
      final model = await _interpreter;
      final labels = await _labels;
      return await compute(_detectObjects, (model.address, frame, labels));
    } finally {
      _busy = false;
    }
  }
}

List<String> _detectObjects((int, CameraFrame, List<String?>) request) {
  final (address, frame, labels) = request;
  final model = Interpreter.fromAddress(address, allocated: true);
  final image = img.copyResize(
    frameToImage(frame, maxSide: _modelSide),
    width: _modelSide,
    height: _modelSide,
    interpolation: img.Interpolation.linear,
  );
  model.getInputTensor(0).setTo(image.getBytes(order: img.ChannelOrder.rgb));
  model.invoke();

  Float32List output(int index) {
    final bytes = model.getOutputTensor(index).data;
    return bytes.buffer.asFloat32List(
      bytes.offsetInBytes,
      bytes.lengthInBytes ~/ 4,
    );
  }

  return selectObjectLabels(output(1), output(2), output(3).single, labels);
}

@visibleForTesting
List<String> selectObjectLabels(
  List<double> classes,
  List<double> scores,
  double count,
  List<String?> labels,
) {
  if (!count.isFinite || count < 0 || count != count.truncateToDouble()) {
    return [];
  }
  if (count > classes.length || count > scores.length) return [];
  final result = <String>{};
  for (var i = 0; i < count && result.length < 3; i++) {
    final score = scores[i];
    final index = classes[i];
    if (!score.isFinite ||
        score < 0.55 ||
        score > 1 ||
        !index.isFinite ||
        index < 0 ||
        index >= labels.length ||
        index != index.truncateToDouble()) {
      continue;
    }
    final label = labels[index.toInt()];
    if (label != null) result.add(label);
  }
  return result.toList();
}
