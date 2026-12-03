import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../reminders/reminder_store.dart';
import '../speech/speaker.dart';

/// سرعة الكلام (UC-12): عادي ← أسرع ← أبطأ ← عادي.
enum SpeechSpeed { normal, faster, slower }

/// سرعات صوت الموبايل من assets/config/speech.json.
class SpeechConfig {
  const SpeechConfig({required this.rates, required this.maxVoices});

  final Map<SpeechSpeed, double> rates;
  final int maxVoices;

  static const asset = 'assets/config/speech.json';

  factory SpeechConfig.fromJson(Map<String, dynamic> json) {
    final rates = json['rates'] as Map<String, dynamic>;
    return SpeechConfig(
      rates: {for (final s in SpeechSpeed.values) s: (rates[s.name] as num).toDouble()},
      maxVoices: json['max_voices'] as int,
    );
  }

  static Future<SpeechConfig> load() async =>
      SpeechConfig.fromJson(jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>);
}

/// إعدادات المستخدم على الموبايل بس (UC-01، UC-12، T15): أول تشغيل خلص ولا لأ، والموافقة،
/// وسرعة الكلام، والصوت. بتتحفظ على طول، ومن غير نت.
class AppSettings extends ChangeNotifier {
  AppSettings({required this.store, required this.speaker, required this.config, required this.strings});

  final KeyValueStore store;
  final AppStrings strings;
  final Speaker speaker;
  final SpeechConfig config;

  static const key = 'settings.v1';

  bool _onboarded = false;

  /// أول تشغيل خلص (لو لأ، التطبيق بيفتح عليه).
  bool get onboarded => _onboarded;

  bool? _consent;

  /// الموافقة على الخصوصية. null = لسه ماحدش اختار. false = الفلوس والتذكيرات بس (UC-01).
  bool? get consent => _consent;

  SpeechSpeed _speed = SpeechSpeed.normal;
  SpeechSpeed get speed => _speed;

  String? _voice;

  /// اسم الصوت المختار (من [Speaker.arabicVoices])، أو null = أول صوت عربي.
  String? get voice => _voice;

  List<String> _voices = const [];

  /// الأصوات اللي ممكن يختار منها (أقصى عدد في speech.json).
  List<String> get voices => _voices;

  /// بيحمّل الإعدادات ويطبّق السرعة والصوت. بعد ما الصوت يتجهّز ([Speaker.init]).
  Future<void> load() async {
    final raw = await store.read(key);
    if (raw != null) {
      try {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        _onboarded = json['onboarded'] as bool? ?? false;
        _consent = json['consent'] as bool?;
        _speed = SpeechSpeed.values.firstWhere((s) => s.name == json['speed'], orElse: () => SpeechSpeed.normal);
        _voice = json['voice'] as String?;
      } on Object {
        // ملف بايظ: الإعدادات الافتراضية.
      }
    }
    await refreshVoices();
    await _apply();
    notifyListeners();
  }

  /// قايمة الأصوات من الموبايل (بعد ما الصوت يتجهّز).
  Future<void> refreshVoices() async {
    final all = await speaker.arabicVoices();
    _voices = all.take(config.maxVoices).toList();
    if (_voice != null && !_voices.contains(_voice)) _voice = null;
    notifyListeners();
  }

  Future<void> finishOnboarding() async {
    _onboarded = true;
    await _save();
  }

  Future<void> setConsent(bool value) async {
    _consent = value;
    await _save();
  }

  /// الصف بيتغيّر للي بعده ويسمع مثال (UC-12).
  Future<void> nextSpeed() async {
    _speed = SpeechSpeed.values[(_speed.index + 1) % SpeechSpeed.values.length];
    await _save();
    await _apply();
    await _sample();
  }

  /// Direct speed selection for explicit voice commands, persisted locally.
  Future<void> setSpeed(SpeechSpeed speed, {bool playSample = true}) async {
    _speed = speed;
    await _save();
    await _apply();
    if (playSample) await _sample();
  }

  /// الصوت اللي بعده (لو فيه أكتر من صوت) ويسمع مثال.
  Future<void> nextVoice() async {
    if (_voices.isEmpty) return;
    final i = _voice == null ? 0 : _voices.indexOf(_voice!);
    await chooseVoice(_voices[(i + 1) % _voices.length]);
  }

  /// اختيار صوت بالاسم (أول تشغيل) ويسمع مثال.
  Future<void> chooseVoice(String name) async {
    _voice = name;
    await _save();
    await _apply();
    await _sample();
  }

  /// رقم الصوت المختار (من 1) للعرض، أو null لو مفيش أصوات.
  int? get voiceNumber {
    if (_voices.isEmpty) return null;
    final i = _voice == null ? 0 : _voices.indexOf(_voice!);
    return (i < 0 ? 0 : i) + 1;
  }

  Future<void> _sample() async {
    await speaker.stop();
    await speaker.say(strings.voiceSample);
  }

  Future<void> _apply() async {
    await speaker.setRate(config.rates[_speed]!);
    final voice = _voice;
    if (voice != null) await speaker.useVoice(voice);
  }

  Future<void> _save() async {
    notifyListeners();
    await store.save(
      key,
      jsonEncode({'onboarded': _onboarded, 'consent': _consent, 'speed': _speed.name, 'voice': _voice}),
    );
  }
}
