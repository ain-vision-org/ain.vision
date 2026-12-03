// CLAUDE.md «ممنوع»: حفظ أي صورة، وأي محتوى في السجل. الكاميرا عرض بس.
// الاختبار ده بيقرا كود التطبيق ويتأكد إن مفيش التقاط صور ولا كتابة ملفات.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const forbidden = <String>[
  'takePicture',
  'startVideoRecording',
  'writeAsBytes',
  'writeAsString',
  'openWrite',
  'saveTo(',
  'path_provider',
  'image_gallery_saver',
  'gallery_saver',
  'gal/',
];

void main() {
  test('مفيش التقاط ولا حفظ صور في lib/', () {
    final problems = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final code = f.readAsStringSync();
      for (final word in forbidden) {
        if (code.contains(word)) problems.add('${f.path}: $word');
      }
    }
    expect(problems, isEmpty);
  });

  test('مفيش أي حاجة بتتكتب في السجل من lib/ (ولا شاشة التشخيص)', () {
    // CLAUDE.md «ممنوع»: أي محتوى في السجل الفني. التشخيص (قرار 29) على الشاشة بس.
    final logging = RegExp(r'\bprint\(|debugPrint|dart:developer|\blog\(|stdout|stderr|Logger\(');
    final problems = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].trimLeft().startsWith('//')) continue;
        if (logging.hasMatch(lines[i])) problems.add('${f.path}:${i + 1}: ${lines[i].trim()}');
      }
    }
    expect(problems, isEmpty);
  });

  test('مفيش مكتبات حفظ صور أو ملفات في pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final pkg in ['path_provider', 'image_gallery_saver', 'gallery_saver', 'gal:']) {
      expect(pubspec.contains(pkg), isFalse, reason: pkg);
    }
  });

  test('أندرويد يطلب المايك بعد T18 فقط، وممنوع أذونات التخزين', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final permissions = RegExp(r'<uses-permission\b[^>]*>').allMatches(manifest).map((m) => m.group(0)!);
    final kept = <String>[];
    final removed = <String>[];
    for (final tag in permissions) {
      final name = RegExp(r'android:name="([^"]+)"').firstMatch(tag)!.group(1)!;
      (tag.contains('tools:node="remove"') ? removed : kept).add(name);
    }
    expect(kept, [
      'android.permission.CAMERA',
      'android.permission.RECORD_AUDIO', // T18: push-to-talk only
      'android.permission.INTERNET', // backend OCR, no silent uploads
      // T13: التذكيرات (scripts/apk_permissions.json).
      'android.permission.POST_NOTIFICATIONS',
      'android.permission.USE_EXACT_ALARM',
      'android.permission.SCHEDULE_EXACT_ALARM',
      'android.permission.USE_FULL_SCREEN_INTENT',
      'android.permission.RECEIVE_BOOT_COMPLETED',
      'android.permission.VIBRATE',
    ]);
    expect(kept, contains('android.permission.RECORD_AUDIO'));
    // مكتبة camera_android_camerax بتطلبهم في الـ manifest بتاعها، ولازم نشيلهم صراحةً.
    expect(
      removed,
      containsAll([
        'android.permission.WRITE_EXTERNAL_STORAGE',
        // T07: بيتزوّد لوحده من مكتبة الموديل أو الصوت.
        'android.permission.READ_PHONE_STATE',
      ]),
    );
  });
}
