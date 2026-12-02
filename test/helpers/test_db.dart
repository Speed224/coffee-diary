import 'package:coffee_diary/core/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens an in-memory database that is closed automatically after the test.
/// The preset waters are off unless [presetWaters] (ADR-0040), so tests of
/// other features keep an empty waters table.
AppDatabase createTestDb({bool presetWaters = false}) {
  final db = AppDatabase.inMemory(seedPresetWaters: presetWaters);
  addTearDown(db.close);
  return db;
}
