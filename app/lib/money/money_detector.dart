import 'dart:isolate';
import 'dart:typed_data';

import 'package:tflite_flutter/tflite_flutter.dart';

import '../camera/camera_frame.dart';
import 'frame_converter.dart';
import 'money_logic.dart';
import 'money_settings.dart';
import 'yolo_decoder.dart';

/// نتيجة لقطة: الورق اللي فيها (مكانه في اللقطة المعدولة)، ووقت كل جزء (لشاشة التشخيص).
class DetectorResult {
  const DetectorResult(this.detections, {this.prepare = Duration.zero, this.model = Duration.zero});

  final List<Detection> detections;

  /// تجهيز اللقطة للموديل (لف وتصغير وألوان).
  final Duration prepare;

  /// الموديل نفسه وفك نتيجته.
  final Duration model;
}

/// محوّل موديل الفلوس: لقطة ← الورق اللي فيها. الاختبارات بتستخدم نسخة وهمية.
abstract class MoneyDetector {
  /// بيرجع false لو الموديل مااشتغلش. [gpu]: يجرّب GPU الأول (null = اللي في money.json).
  Future<bool> load({bool? gpu});

  Future<DetectorResult> detect(CameraFrame frame);

  /// الموديل شغال على GPU دلوقتي.
  bool get usingGpu;

  /// الموديل مفتوح. لو بقى false بعد ما كان شغال (الرجوع من الـ GPU فشل): الفلوس مش شغالة.
  bool get isLoaded;

  /// آخر مرة طلبنا GPU، فشل ورجعنا CPU.
  bool get gpuFailed;

  void close();
}

/// money.tflite على الموبايل من غير نت. التحويل والموديل بيشتغلوا في isolate تاني
/// عشان الشاشة ماتهنجش. لقطة واحدة بس في كل مرة (MoneyWatcher بيتأكد من ده).
/// عدد الـ threads والـ GPU من money.json (قرار 30): لو الـ GPU فشل وهو بيفتح أو في لقطة، بيرجع CPU.
class TfliteMoneyDetector implements MoneyDetector {
  TfliteMoneyDetector(this.settings);

  final MoneySettings settings;
  Interpreter? _interpreter;
  Delegate? _delegate;
  bool _usingGpu = false;
  bool _gpuFailed = false;

  @override
  bool get usingGpu => _usingGpu;

  @override
  bool get gpuFailed => _gpuFailed;

  @override
  bool get isLoaded => _interpreter != null;

  @override
  Future<bool> load({bool? gpu}) async {
    close();
    _gpuFailed = false;
    if (gpu ?? settings.gpu) {
      if (await _open(gpu: true)) return true;
      _gpuFailed = true;
    }
    return _open(gpu: false);
  }

  Future<bool> _open({required bool gpu}) async {
    final options = InterpreterOptions()..threads = settings.threads;
    Delegate? delegate;
    Interpreter? interpreter;
    try {
      if (gpu) {
        delegate = GpuDelegateV2();
        options.addDelegate(delegate);
      }
      interpreter = await Interpreter.fromAsset(settings.modelAsset, options: options);
      interpreter.allocateTensors();
      _interpreter = interpreter;
      _delegate = delegate;
      _usingGpu = gpu;
      return true;
    } catch (_) {
      interpreter?.close();
      delegate?.delete();
      return false;
    } finally {
      options.delete();
    }
  }

  @override
  Future<DetectorResult> detect(CameraFrame frame) async {
    final interpreter = _interpreter;
    if (interpreter == null) return const DetectorResult([]);
    final address = interpreter.address;
    final size = settings.inputSize;
    final classCount = settings.classes.length;
    final minConfidence = settings.noise;
    final nmsIou = settings.nmsIou;
    try {
      return await Isolate.run(() {
        final watch = Stopwatch()..start();
        final input = frameToInput(frame, size);
        final prepare = watch.elapsed;
        final model = Interpreter.fromAddress(address, allocated: true);
        model.getInputTensor(0).setTo(input.buffer.asUint8List());
        model.invoke();
        final bytes = Uint8List.fromList(model.getOutputTensor(0).data);
        final raw = decodeYolo(
          bytes.buffer.asFloat32List(),
          classCount: classCount,
          minConfidence: minConfidence,
          nmsIou: nmsIou,
        );
        final detections = [
          for (final d in raw)
            Detection(
              d.classIndex,
              d.confidence,
              modelBoxToFrame(d.box, width: frame.width, height: frame.height, rotation: frame.rotation, size: size),
            ),
        ];
        return DetectorResult(detections, prepare: prepare, model: watch.elapsed - prepare);
      });
    } catch (_) {
      // الـ GPU فشل وهو شغال (بعض الموبايلات مابتسمحش بيه من thread تاني): نرجع CPU ونكمّل.
      // لو الـ CPU كمان مافتحش: isLoaded بيبقى false والـ watcher بيقول إن الموديل مااشتغلش.
      if (_usingGpu) {
        await load(gpu: false);
        _gpuFailed = true;
        return const DetectorResult([]);
      }
      rethrow;
    }
  }

  @override
  void close() {
    _interpreter?.close();
    _interpreter = null;
    _delegate?.delete();
    _delegate = null;
    _usingGpu = false;
  }
}
