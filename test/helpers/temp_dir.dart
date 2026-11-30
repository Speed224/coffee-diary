import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A fresh temporary directory, deleted after the test.
Directory createTestDir() {
  final dir = Directory.systemTemp.createTempSync('coffee_diary_test_');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}
