import 'dart:isolate';
import 'dart:typed_data';

import 'package:tflite_flutter/tflite_flutter.dart';

import '../camera/camera_frame.dart';
import 'frame_converter.dart';
import 'money_logic.dart';
import 'money_settings.dart';
import 'yolo_decoder.dart';

/// محوّل موديل الفلوس: لقطة ← الورق اللي فيها. الاختبارات بتستخدم نسخة وهمية.
abstract class MoneyDetector {
  /// بيرجع false لو الموديل مااشتغلش.
  Future<bool> load();

  Future<List<Detection>> detect(CameraFrame frame);

  void close();
}

/// money.tflite على الموبايل من غير نت. التحويل والموديل بيشتغلوا في isolate تاني
/// عشان الشاشة ماتهنجش. لقطة واحدة بس في كل مرة (MoneyWatcher بيتأكد من ده).
class TfliteMoneyDetector implements MoneyDetector {
  TfliteMoneyDetector(this.settings);

  final MoneySettings settings;
  Interpreter? _interpreter;

  @override
  Future<bool> load() async {
    try {
      final interpreter = await Interpreter.fromAsset(settings.modelAsset);
      interpreter.allocateTensors();
      _interpreter = interpreter;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<Detection>> detect(CameraFrame frame) {
    final interpreter = _interpreter;
    if (interpreter == null) return Future.value(const []);
    final address = interpreter.address;
    final size = settings.inputSize;
    final classCount = settings.classes.length;
    final minConfidence = settings.noise;
    final nmsIou = settings.nmsIou;
    return Isolate.run(() {
      final model = Interpreter.fromAddress(address, allocated: true);
      model.getInputTensor(0).setTo(frameToInput(frame, size).buffer.asUint8List());
      model.invoke();
      final bytes = Uint8List.fromList(model.getOutputTensor(0).data);
      return decodeYolo(
        bytes.buffer.asFloat32List(),
        classCount: classCount,
        minConfidence: minConfidence,
        nmsIou: nmsIou,
      );
    });
  }

  @override
  void close() {
    _interpreter?.close();
    _interpreter = null;
  }
}
