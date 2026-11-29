import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_db.dart';

void main() {
  test('schema version is 1 and the settings table exists', () async {
    final db = createTestDb();
    expect(db.schemaVersion, 1);
    final rows = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='settings'",
        )
        .get();
    expect(rows, hasLength(1));
  });

  test('foreign keys pragma is on', () async {
    final db = createTestDb();
    final r = await db.customSelect('PRAGMA foreign_keys').getSingle();
    expect(r.read<int>('foreign_keys'), 1);
  });
}
