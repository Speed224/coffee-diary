import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/water_params.dart';
import 'package:coffee_diary/core/export/export_tables.dart';
import 'package:coffee_diary/core/sync/sync_content.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';
import 'package:coffee_diary/core/sync/sync_targets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_db.dart';

/// Registry guards: a new FK or column cannot be forgotten by sync.
void main() {
  test('every FK into a target table counts as a use', () {
    for (final t in syncTargets) {
      final expected = {
        for (final MapEntry(key: table, value: columns)
            in exportReferences.entries)
          for (final MapEntry(key: column, value: parent) in columns.entries)
            if (parent == t.tableKey) '$table.$column',
      };
      expect({for (final u in t.uses) '${u.tableKey}.${u.column}'}, expected);
    }
  });

  test('fields are columns; keys are well formed; one per catalog kind', () {
    final db = createTestDb();
    for (final t in syncTargets) {
      expect(syncTargetKeyPattern.hasMatch(t.key), isTrue, reason: t.key);
      final columns = {
        for (final c in exportTableOf(t.tableKey).table(db).$columns)
          jsonName(c.name),
      };
      expect(columns, containsAll([...t.fields, ...t.fixed.keys]));
      expect(t.fields, containsAll(t.required));
      expect(t.fields.toSet().intersection(nonContentKeys), isEmpty);
    }
    expect(
      [for (final t in syncTargets) t.key]
          .where((k) => k.startsWith('catalog.')),
      [for (final kind in CatalogKind.values) catalogTargetKey(kind)],
    );
  });

  test('content ignores order, archive and timestamps', () {
    final table = exportTableOf('waters');
    Water water({int sortOrder = 0, bool archived = false, int year = 2026}) =>
        Water(
          id: 'w',
          createdAt: DateTime.utc(year),
          updatedAt: DateTime.utc(year),
          name: 'W',
          kind: WaterKind.bottled,
          sortOrder: sortOrder,
          archived: archived,
        );
    final base = syncContent(table, water());
    expect(
      syncContent(table, water(sortOrder: 4, archived: true, year: 2030)),
      base,
    );
    expect(syncContent(table, water().copyWith(name: 'X')), isNot(base));
  });
}
