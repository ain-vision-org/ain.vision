import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('COCO Arabic class dictionary is complete and has no empty labels', () async {
    final asset = await rootBundle.loadString('assets/config/coco_ar.json');
    final labels = jsonDecode(asset) as Map<String, dynamic>;
    expect(labels.length, 80);
    expect(labels['person'], 'شخص');
    expect(labels['car'], 'عربية');
    expect(labels['cell phone'], 'موبايل');
    for (final entry in labels.entries) {
      expect(entry.key.trim(), isNotEmpty);
      expect((entry.value as String).trim(), isNotEmpty);
    }
  });
}
