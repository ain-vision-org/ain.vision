// اختيار صوت عربي شغال من غير نت.
import 'dart:io';

import 'package:ain/speech/speaker.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, String> voice(String name, String locale, {bool network = false, String features = ''}) => {
  'name': name,
  'locale': locale,
  'network_required': network ? '1' : '0',
  'features': features,
};

void main() {
  test('المصري الأول', () {
    final picked = pickArabicVoice([voice('en', 'en-US'), voice('sa', 'ar-SA'), voice('eg', 'ar-EG')]);
    expect(picked?['name'], 'eg');
  });

  test('مفيش مصري: أي عربي', () {
    expect(pickArabicVoice([voice('en', 'en-US'), voice('ar', 'ar')])?['name'], 'ar');
  });

  test('الصوت اللي محتاج نت أو مش متنزّل مايتختارش', () {
    final picked = pickArabicVoice([
      voice('eg-net', 'ar-EG', network: true),
      voice('eg-missing', 'ar-EG', features: 'networkTimeoutMs\tnotInstalled'),
    ]);
    expect(picked, isNull);
  });

  test('مفيش أصوات عربي خالص: null', () {
    expect(pickArabicVoice([voice('en', 'en-US')]), isNull);
    expect(pickArabicVoice(const []), isNull);
  });

  test('أندرويد 11+ لازم يلاقي محرّك الصوت (queries في الـ manifest)', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android.intent.action.TTS_SERVICE'));
  });
}
