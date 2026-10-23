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

  test('أندرويد مش طالب إذن تخزين ولا مايك', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final perm in ['WRITE_EXTERNAL_STORAGE', 'READ_MEDIA_IMAGES', 'RECORD_AUDIO']) {
      expect(manifest.contains(perm), isFalse, reason: perm);
    }
    expect(manifest.contains('android.permission.CAMERA'), isTrue);
  });
}
