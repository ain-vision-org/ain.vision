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
import 'package:ain/reminders/alarm_adapter.dart';
import 'package:ain/reminders/reminder_settings.dart';
import 'package:ain/reminders/reminder_store.dart';
import 'package:ain/settings/app_settings.dart';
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

  List<String> voices = const ['ar-eg-x-1', 'ar-xa-x-2'];
  String? voice;
  double? rate;

  @override
  Future<List<String>> arabicVoices() async => available ? voices : const [];

  @override
  Future<void> useVoice(String name) async => voice = name;

  @override
  Future<void> setRate(double rate) async => this.rate = rate;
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

/// تخزين في الذاكرة بدل SharedPreferences.
class MemoryStore implements KeyValueStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> save(String key, String value) async {
    values[key] = value;
  }
}

/// رنّة اتجدولت في [FakeAlarms].
class ScheduledAlarm {
  ScheduledAlarm({required this.id, required this.title, required this.at, required this.daily, required this.payload});

  final int id;
  final String title;
  final DateTime at;
  final bool daily;
  final String payload;
}

/// رنّات وهمية: بتسجّل اللي اتجدول، ومن غير موبايل.
class FakeAlarms implements AlarmScheduler {
  FakeAlarms({this.granted = AlarmPermissions.granted, this.launch});

  AlarmPermissions granted;
  AlarmTap? launch;
  void Function(AlarmTap tap)? onTap;
  final scheduled = <int, ScheduledAlarm>{};
  int requestCalls = 0;
  int settingsCalls = 0;
  int cancelAllCalls = 0;

  @override
  Future<void> init(void Function(AlarmTap tap) onTap) async {
    this.onTap = onTap;
  }

  @override
  Future<AlarmTap?> launchTap() async => launch;

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime at,
    required bool daily,
    required String payload,
  }) async {
    scheduled[id] = ScheduledAlarm(id: id, title: title, at: at, daily: daily, payload: payload);
  }

  @override
  Future<void> cancel(int id) async {
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
    scheduled.clear();
  }

  @override
  Future<AlarmPermissions> permissions() async => granted;

  @override
  Future<AlarmPermissions> requestPermissions() async {
    requestCalls++;
    return granted;
  }

  @override
  Future<void> openSettings() async => settingsCalls++;

  int releaseCalls = 0;
  int fullScreenCalls = 0;

  @override
  Future<void> requestFullScreen() async => fullScreenCalls++;

  @override
  Future<void> releaseLockScreen() async => releaseCalls++;
}

/// الإعدادات الحقيقية من assets/config/reminders.json.
ReminderSettings realReminderSettings() => ReminderSettings.fromJson(
  jsonDecode(File('assets/config/reminders.json').readAsStringSync()) as Map<String, dynamic>,
);

/// الإعدادات الحقيقية من assets/config/speech.json.
SpeechConfig realSpeechConfig() =>
    SpeechConfig.fromJson(jsonDecode(File('assets/config/speech.json').readAsStringSync()) as Map<String, dynamic>);
