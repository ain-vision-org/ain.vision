import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ain/camera/camera_adapter.dart';
import 'package:ain/camera/camera_frame.dart';
import 'package:ain/camera/permission_adapter.dart';
import 'package:ain/money/money_detector.dart';
import 'package:ain/money/money_logic.dart';
import 'package:ain/money/money_settings.dart';
import 'package:ain/speech/speaker.dart';
import 'package:flutter/widgets.dart';

/// الإعدادات الحقيقية من assets/config/money.json.
MoneySettings realSettings() =>
    MoneySettings.fromJson(jsonDecode(File('assets/config/money.json').readAsStringSync()) as Map<String, dynamic>);

/// لقطة فاضية (الموديل الوهمي مابيبصش عليها).
CameraFrame blankFrame() => CameraFrame(
  width: 2,
  height: 2,
  y: Uint8List(4),
  u: Uint8List(1),
  v: Uint8List(1),
  yRowStride: 2,
  uvRowStride: 1,
  uvPixelStride: 1,
  rotation: 0,
);

/// موديل وهمي: بيرجع [next] لكل لقطة، بأوقات وهمية.
class FakeDetector implements MoneyDetector {
  FakeDetector({this.loads = true, this.gpuWorks = true});

  bool loads;

  /// لو false: طلب الـ GPU بيفشل وبيرجع CPU (زي الموبايل اللي مابيدعموش).
  bool gpuWorks;
  List<Detection> next = const [];
  Completer<void>? detectGate;
  int detectCalls = 0;
  int closeCalls = 0;
  final loadRequests = <bool?>[];

  @override
  bool usingGpu = false;

  @override
  bool isLoaded = false;

  /// لو false: الرجوع للـ CPU بعد ما الـ GPU يقع وهو شغال بيفشل.
  bool cpuReloadWorks = true;

  @override
  bool gpuFailed = false;

  @override
  Future<bool> load({bool? gpu}) async {
    loadRequests.add(gpu);
    gpuFailed = gpu == true && !gpuWorks;
    usingGpu = gpu == true && gpuWorks;
    isLoaded = loads;
    return loads;
  }

  @override
  Future<DetectorResult> detect(CameraFrame frame) async {
    detectCalls++;
    await detectGate?.future;
    return DetectorResult(next, prepare: const Duration(milliseconds: 40), model: const Duration(milliseconds: 120));
  }

  @override
  void close() => closeCalls++;
}

class FakeSpeaker implements Speaker {
  FakeSpeaker({this.available = true});

  bool available;
  final said = <String>[];
  int stopCalls = 0;

  @override
  void Function()? onStart;

  @override
  Future<bool> init() async => available;

  /// الوقت الوهمي اللي الصوت بياخده لحد ما يبدأ (بيتزوّد على ساعة الاختبار لو موجودة).
  Duration startDelay = Duration.zero;
  void Function(Duration)? advanceClock;

  @override
  Future<void> say(String text) async {
    said.add(text);
    advanceClock?.call(startDelay);
    onStart?.call();
  }

  @override
  Future<void> stop() async => stopCalls++;
}

class FakePermission implements PermissionAdapter {
  FakePermission(this.current, {CameraPermission? onRequest}) : onRequest = onRequest ?? current;

  /// اللي status() بترجعه.
  CameraPermission current;

  /// اللي request() بترجعه (وبتبقى هي الحالة بعدها).
  CameraPermission onRequest;

  /// لو مش null: request() بتستنى لحد ما الاختبار يكمّلها.
  Completer<void>? requestGate;

  int statusCalls = 0;
  int requestCalls = 0;
  int settingsCalls = 0;

  @override
  Future<CameraPermission> status() async {
    statusCalls++;
    return current;
  }

  @override
  Future<CameraPermission> request() async {
    requestCalls++;
    await requestGate?.future;
    current = onRequest;
    return current;
  }

  @override
  Future<void> openSettings() async => settingsCalls++;
}

class FakeCamera implements CameraAdapter {
  FakeCamera([this.result = CameraOpenResult.opened]);

  CameraOpenResult result;
  Completer<void>? openGate;
  int openCalls = 0;
  int closeCalls = 0;
  bool isOpen = false;

  @override
  void Function(CameraFrame frame)? onFrame;

  @override
  Future<CameraOpenResult> open() async {
    openCalls++;
    await openGate?.future;
    isOpen = result == CameraOpenResult.opened;
    return result;
  }

  @override
  Widget buildPreview() => const SizedBox.expand(key: Key('fake-preview'));

  @override
  Future<void> close() async {
    closeCalls++;
    isOpen = false;
  }
}
