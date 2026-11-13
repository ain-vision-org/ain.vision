import 'package:flutter_tts/flutter_tts.dart';

/// محوّل الصوت: صوت الموبايل مؤقتًا (T07)، وهيتبدّل بالجمل المحفوظة في T09.
abstract class Speaker {
  /// بيتنادى لما الصوت يبدأ فعلًا (لوقت الصوت في شاشة التشخيص، قرار 29).
  void Function()? onStart;

  /// بيجهّز الصوت، ويرجع false لو مفيش صوت عربي متنزّل على الموبايل.
  Future<bool> init();

  /// بيقول الجملة بعد اللي بيتقال دلوقتي (مابيقطعوش).
  Future<void> say(String text);

  Future<void> stop();

  /// أسامي الأصوات العربي اللي شغالة من غير نت (المصري الأول)، للاختيار في أول تشغيل والإعدادات (T15).
  Future<List<String>> arabicVoices();

  /// بيختار صوت بالاسم (من [arabicVoices]).
  Future<void> useVoice(String name);

  /// سرعة الكلام (من assets/config/speech.json).
  Future<void> setRate(double rate);
}

/// بيختار صوت عربي شغال من غير نت من قايمة أصوات الموبايل (المصري الأول). null لو مفيش.
/// كل صوت: {name, locale, network_required: "0"/"1", features: كلمات بينها tab}.
Map<String, String>? pickArabicVoice(List<Map<String, String>> voices) {
  final offline = offlineArabicVoices(voices);
  return offline.isEmpty ? null : offline.first;
}

/// الأصوات العربي اللي شغالة من غير نت، والمصري (ar-EG) الأول.
List<Map<String, String>> offlineArabicVoices(List<Map<String, String>> voices) {
  final offline = [
    for (final v in voices)
      if ((v['locale'] ?? '').toLowerCase().startsWith('ar') &&
          v['network_required'] != '1' &&
          !(v['features'] ?? '').split('\t').contains('notInstalled'))
        v,
  ];
  bool egyptian(Map<String, String> v) => v['locale']!.toLowerCase().startsWith('ar-eg');
  return [...offline.where(egyptian), ...offline.where((v) => !egyptian(v))];
}

class PhoneSpeaker implements Speaker {
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  List<Map<String, String>> _voices = const [];
  Future<bool>? _init;

  @override
  void Function()? onStart;

  /// مرة واحدة بس لو نجحت: الفلوس والإعدادات والتذكيرات بيشاركوا نفس الصوت، والنداء التاني
  /// مايرجّعش الصوت اللي المستخدم اختاره للافتراضي. لو فشلت (مفيش صوت عربي، أو المحرّك لسه ماربطش)
  /// النداء الجاي بيجرّب تاني.
  @override
  Future<bool> init() async {
    final ok = await (_init ??= _initOnce());
    if (!ok) _init = null;
    return ok;
  }

  Future<bool> _initOnce() async {
    try {
      await _tts.setQueueMode(1); // 1 = بعد اللي بيتقال
      _tts.setStartHandler(() => onStart?.call());
      final raw = await _tts.getVoices as List? ?? const [];
      final voices = [
        for (final v in raw)
          {for (final e in (v as Map).entries) e.key.toString(): e.value.toString()},
      ];
      _voices = offlineArabicVoices(voices);
      final voice = pickArabicVoice(voices);
      if (voice == null) return false;
      await _tts.setVoice({'name': voice['name']!, 'locale': voice['locale']!});
      _ready = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> say(String text) async {
    // من غير صوت عربي مانقولش حاجة (كان هيتقرا غلط): الجملة بتظهر على الشاشة بدالها.
    if (!_ready) return;
    try {
      await _tts.speak(text);
    } catch (_) {}
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  @override
  Future<List<String>> arabicVoices() async => [for (final v in _voices) v['name']!];

  @override
  Future<void> useVoice(String name) async {
    for (final v in _voices) {
      if (v['name'] == name) {
        try {
          await _tts.setVoice({'name': v['name']!, 'locale': v['locale']!});
        } catch (_) {}
        return;
      }
    }
  }

  @override
  Future<void> setRate(double rate) async {
    try {
      await _tts.setSpeechRate(rate);
    } catch (_) {}
  }
}
