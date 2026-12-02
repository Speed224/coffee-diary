import 'package:coffee_diary/core/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens an in-memory database that is closed automatically after the test.
/// It starts as a new install: built-ins and the default sync source, no
/// waters (ADR-0043).
AppDatabase createTestDb() {
  final db = AppDatabase.inMemory();
  addTearDown(db.close);
  return db;
}
