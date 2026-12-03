import 'dart:convert';

import 'package:ain/vision/local_objects.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'all model classes with names have Arabic labels in model order',
    () async {
      final modelLabels = await rootBundle.loadString(
        'assets/model/efficientdet-labelmap.txt',
      );
      final translation = await rootBundle.loadString(
        'assets/config/coco_ar.json',
      );
      final mapping = jsonDecode(translation) as Map<String, dynamic>;
      final names = modelLabels.trimRight().split('\n');
      expect(names.length, 90);
      expect(names[17], 'dog');
      expect(mapping['person'], 'شخص');
      expect(
        names.where((label) => label != '???' && !mapping.containsKey(label)),
        isEmpty,
      );
    },
  );

  test(
    'scene output filters weak detections, invalid labels and duplicates',
    () {
      expect(
        selectObjectLabels(
          [0, 0, -1, 2, 1, 2, 3],
          [.9, .8, .7, .3, .7, .7, .74],
          7,
          ['A', 'B', 'C', 'D'],
        ),
        ['A', 'B', 'C'],
      );
      expect(selectObjectLabels([0], [.8], double.nan, ['A']), isEmpty);
      expect(selectObjectLabels([0], [.8], 5, ['A']), isEmpty);
    },
  );
}
