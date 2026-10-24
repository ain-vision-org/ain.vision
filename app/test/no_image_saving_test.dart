// CLAUDE.md «ممنوع»: حفظ أي صورة. الكاميرا عرض بس.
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

  test('مفيش مكتبات حفظ صور أو ملفات في pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final pkg in ['path_provider', 'image_gallery_saver', 'gallery_saver', 'gal:']) {
      expect(pubspec.contains(pkg), isFalse, reason: pkg);
    }
  });

  test('أندرويد مش طالب إذن تخزين ولا مايك (حتى اللي جاي من مكتبة camera)', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final permissions = RegExp(r'<uses-permission\b[^>]*>').allMatches(manifest).map((m) => m.group(0)!);
    final kept = <String>[];
    final removed = <String>[];
    for (final tag in permissions) {
      final name = RegExp(r'android:name="([^"]+)"').firstMatch(tag)!.group(1)!;
      (tag.contains('tools:node="remove"') ? removed : kept).add(name);
    }
    expect(kept, ['android.permission.CAMERA']);
    // مكتبة camera_android_camerax بتطلبهم في الـ manifest بتاعها، ولازم نشيلهم صراحةً.
    expect(
      removed,
      containsAll([
        'android.permission.RECORD_AUDIO',
        'android.permission.WRITE_EXTERNAL_STORAGE',
        // T07: بيتزوّد لوحده من مكتبة الموديل أو الصوت.
        'android.permission.READ_PHONE_STATE',
      ]),
    );
  });
}
