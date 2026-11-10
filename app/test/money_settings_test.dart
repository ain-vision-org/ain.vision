// ملف الإعدادات assets/config/money.json لازم يوافق الموديل وتقييمه (T06) وملف الجمل.
import 'dart:convert';
import 'dart:io';

import 'package:ain/l10n/app_localizations_ar.dart';
import 'package:ain/money/money_logic.dart';
import 'package:ain/money/money_settings.dart';
import 'package:ain/money/money_watcher.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Map<String, dynamic> rawJson() =>
    jsonDecode(File('assets/config/money.json').readAsStringSync()) as Map<String, dynamic>;

void main() {
  final settings = realSettings();

  test('الحدود والتوقيتات اللي صاحب المشروع وافق عليها (T07)', () {
    expect(settings.high, 0.90);
    expect(settings.low, 0.65);
    expect(settings.noise, 0.40);
    expect(settings.goneAfter, const Duration(milliseconds: 1500));
    expect(settings.unsureHold, const Duration(seconds: 1));
    expect(settings.unsureRepeat, const Duration(seconds: 5));
  });

  test('أرقام المتابعة وسرعة الموديل (T11a، تقدير لحد القياس)', () {
    expect(settings.averageFrames, 3);
    expect(settings.matchIou, 0.3);
    expect(settings.flipAreaRatio, 0.5);
    expect(settings.flipMissedFrames, 2);
    expect(settings.repeatCooldown, const Duration(seconds: 2));
    expect(settings.sceneSettle, const Duration(milliseconds: 600));
    expect(settings.threads, 4);
    expect(settings.gpu, isFalse);
  });

  test('average_frames أو flip_missed_frames أو threads أقل من 1: الملف بيترفض', () {
    for (final (section, key) in [
      ('tracking', 'average_frames'),
      ('tracking', 'flip_missed_frames'),
      ('runtime', 'threads'),
    ]) {
      final json = rawJson();
      (json[section] as Map)[key] = 0;
      expect(() => MoneySettings.fromJson(json), throwsFormatException, reason: key);
    }
  });

  test('الحد العالي زي temporary_high في model/data_config.yaml', () {
    final yaml = File('../model/data_config.yaml').readAsStringSync();
    final match = RegExp(r'^\s*temporary_high:\s*([0-9.]+)', multiLine: true).firstMatch(yaml);
    expect(match, isNotNull);
    expect(settings.high, double.parse(match!.group(1)!));
  });

  test('الفئات بنفس ترتيب model/classes.yaml وبنفس القيم', () {
    final yaml = File('../model/classes.yaml').readAsStringSync();
    final rows = RegExp(r'^\s*- \{id: (\w+),.*?value: (\w+)', multiLine: true).allMatches(yaml).toList();
    expect(rows, isNotEmpty);
    expect([for (final c in settings.classes) c.id], [for (final r in rows) r.group(1)]);
    expect([for (final c in settings.classes) c.value], [for (final r in rows) int.tryParse(r.group(2)!)]);
  });

  test('الفئات = عدد خانات الفئات في money.tflite (13 = 4 للمربع + 9)', () {
    expect(settings.classes.length, 9);
    expect(File(settings.modelAsset).existsSync(), isTrue);
  });

  test('كل فئة ليها قيمة ليها جملة في ملف الجمل', () {
    final s = AppStringsAr();
    for (final c in settings.classes.where((c) => c.value != null)) {
      expect(moneyPhrase(s, MoneySpeech.value(c.value!)), isNotEmpty, reason: c.id);
    }
    expect(moneyPhrase(s, MoneySpeech.value(10)), 'دي عشرة جنيه');
  });

  test('الحدود بالترتيب الغلط: الملف بيترفض', () {
    final json = rawJson();
    (json['thresholds'] as Map)['low'] = 0.95;
    expect(() => MoneySettings.fromJson(json), throwsFormatException);
  });

  test('الملف متسجّل في pubspec.yaml عشان يدخل في الـ APK', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains(MoneySettings.asset));
    expect(pubspec, contains(settings.modelAsset));
  });
}
