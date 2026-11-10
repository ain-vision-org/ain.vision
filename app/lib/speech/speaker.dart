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
}

/// بيختار صوت عربي شغال من غير نت من قايمة أصوات الموبايل (المصري الأول). null لو مفيش.
/// كل صوت: {name, locale, network_required: "0"/"1", features: كلمات بينها tab}.
Map<String, String>? pickArabicVoice(List<Map<String, String>> voices) {
  final offline = [
    for (final v in voices)
      if ((v['locale'] ?? '').toLowerCase().startsWith('ar') &&
          v['network_required'] != '1' &&
          !(v['features'] ?? '').split('\t').contains('notInstalled'))
        v,
  ];
  if (offline.isEmpty) return null;
  return offline.firstWhere((v) => v['locale']!.toLowerCase().startsWith('ar-eg'), orElse: () => offline.first);
}

class PhoneSpeaker implements Speaker {
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;

  @override
  void Function()? onStart;

  @override
  Future<bool> init() async {
    try {
      await _tts.setQueueMode(1); // 1 = بعد اللي بيتقال
      _tts.setStartHandler(() => onStart?.call());
      final raw = await _tts.getVoices as List? ?? const [];
      final voices = [
        for (final v in raw)
          {for (final e in (v as Map).entries) e.key.toString(): e.value.toString()},
      ];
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
}
