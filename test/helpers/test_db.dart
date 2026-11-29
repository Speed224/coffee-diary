import 'package:coffee_diary/core/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens an in-memory database that is closed automatically after the test.
AppDatabase createTestDb() {
  final db = AppDatabase.inMemory();
  addTearDown(db.close);
  return db;
}
