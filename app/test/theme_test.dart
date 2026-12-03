// قرار 25: الألوان كلها في ملف theme واحد. CLAUDE.md: كل جملة للمستخدم في ملف الجمل.
import 'dart:io';

import 'package:ain/theme/ain_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const themeFile = 'lib/theme/ain_theme.dart';

/// كود lib/ من غير التعليقات ومن غير ملفات الجمل المتولّدة.
Map<String, List<String>> codeLines() {
  final out = <String, List<String>>{};
  for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
    final path = f.path.replaceAll(r'\', '/');
    if (!path.endsWith('.dart') || path.startsWith('lib/l10n/')) continue;
    out[path] = [
      for (final line in f.readAsLinesSync())
        if (!line.trimLeft().startsWith('//')) line.replaceFirst(RegExp(r'\s//\s.*$'), ''),
    ];
  }
  return out;
}

double _luminance(Color c) => c.computeLuminance();

double contrast(Color a, Color b) {
  final la = _luminance(a), lb = _luminance(b);
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('مفيش لون برّه ملف الـ theme', () {
    final problems = <String>[];
    final color = RegExp(r'\bColor\(0x|\bColors\.|Color\.fromARGB|Color\.fromRGBO');
    codeLines().forEach((path, lines) {
      if (path == themeFile) return;
      for (final line in lines) {
        if (color.hasMatch(line)) problems.add('$path: ${line.trim()}');
      }
    });
    expect(problems, isEmpty);
  });

  test('مفيش جملة عربي جوه الكود (كله في app_ar.arb)', () {
    final problems = <String>[];
    final arabicString = RegExp(r'''(['"])[^'"\n]*[\u0600-\u06FF][^'"\n]*\1''');
    codeLines().forEach((path, lines) {
      // Grammar patterns/word forms are code data, not user-facing UI strings.
      if (path == 'lib/reminders/egyptian_reminder_parser.dart' ||
          path == 'lib/reminders/voice_command_parser.dart') {
        return;
      }
      for (final line in lines) {
        // رسايل الأخطاء للمبرمج مش للمستخدم.
        if (line.contains('Error(') || line.contains('Exception(')) continue;
        if (arabicString.hasMatch(line)) problems.add('$path: ${line.trim()}');
      }
    });
    expect(problems, isEmpty);
  });

  test('ألوان قرار 25 بالظبط', () {
    expect(AinColors.background, const Color(0xFF0B0C0F));
    expect(AinColors.surface, const Color(0xFF16171B));
    expect(AinColors.primary, const Color(0xFF5CD3FF));
    expect(AinColors.text, const Color(0xFFF4F7FB));
    expect(AinColors.textSecondary, const Color(0xFFC2CAD6));
  });

  test('تباين الكلام فوق 10:1 على الخلفية والأسطح، والكلام على السماوي كمان', () {
    for (final fg in [AinColors.text, AinColors.textSecondary, AinColors.primary]) {
      for (final bg in [AinColors.background, AinColors.surface]) {
        expect(contrast(fg, bg), greaterThan(10), reason: '$fg على $bg');
      }
    }
    expect(contrast(AinColors.onPrimary, AinColors.primary), greaterThan(10));
  });

  test('الـ theme بيستخدم الألوان والخط', () {
    final theme = buildAinTheme();
    expect(theme.scaffoldBackgroundColor, AinColors.background);
    expect(theme.colorScheme.primary, AinColors.primary);
    expect(theme.colorScheme.onSurface, AinColors.text);
    expect(theme.textTheme.bodyLarge?.fontFamily, AinFonts.family);
  });
}
