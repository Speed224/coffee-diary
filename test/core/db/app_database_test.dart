import 'package:coffee_diary/core/db/built_ins.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  test('schema version is 5 and the settings table exists', () async {
    final db = createTestDb();
    expect(db.schemaVersion, 7);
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

  test('all eleven tables exist', () async {
    final db = createTestDb();
    final rows = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' "
          "AND name NOT LIKE 'sqlite_%'",
        )
        .get();
    expect(
      rows.map((r) => r.read<String>('name')).toSet(),
      containsAll([
        'settings',
        'catalog_items',
        'coffees',
        'coffee_catalog_items',
        'lots',
        'brews',
        'grinders',
        'brew_methods',
        'recipes',
        'ratings',
        'rating_flavor_tags',
      ]),
    );
  });

  test('the nine built-in methods are seeded on a fresh database', () async {
    final db = createTestDb();
    final rows = await db.select(db.brewMethods).get();
    expect(rows, hasLength(9));
    expect(rows.map((r) => r.id), contains('method:v60'));
    expect(rows.every((r) => r.createdAt == builtInTimestamp), isTrue);
  });

  test('foreign keys are enforced (lot needs an existing coffee)', () async {
    final db = createTestDb();
    await expectLater(Fixtures(db).lot('missing-coffee'), throwsA(anything));
  });

  test('deleting a lot with brews is blocked by RESTRICT', () async {
    final db = createTestDb();
    final fx = Fixtures(db);
    final lot = await fx.lot(await fx.coffee());
    await fx.brew(lot, 10);
    await expectLater(
      db.customStatement('DELETE FROM lots WHERE id = ?', [lot]),
      throwsA(anything),
    );
  });
}
