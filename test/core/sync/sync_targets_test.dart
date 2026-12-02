import 'dart:convert';

import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/water_params.dart';
import 'package:coffee_diary/core/export/export_tables.dart';
import 'package:coffee_diary/core/sync/sync_content.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';
import 'package:coffee_diary/core/sync/sync_plan.dart';
import 'package:coffee_diary/core/sync/sync_targets.dart';
import 'package:drift/drift.dart' show Value;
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

  test('a baseline from before a new nullable column is not an edit', () {
    final db = createTestDb();
    addTearDown(db.close);
    final table = exportTableOf('waters');
    final same = SyncContentEquality(db, table);
    final row = Water(
      id: 'w',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      name: 'W',
      kind: WaterKind.bottled,
      sortOrder: 0,
      archived: false,
    );
    final now = syncContent(table, row);
    // Written by an older build: no `nitrateMgL` key yet, keys reordered.
    final old = Map.of(jsonDecode(now) as Map<String, Object?>)
      ..remove('nitrateMgL');
    final baseline = jsonEncode(Map.fromEntries(old.entries.toList().reversed));
    expect(baseline, isNot(now));
    expect(same(now, baseline), isTrue);
    // A key a newer build dropped, still null, is no edit either.
    final dropped = jsonEncode({...old, 'gone': null});
    expect(same(now, dropped), isTrue);
    // A real edit still counts, and no baseline is never the same.
    expect(
      same(syncContent(table, row.copyWith(name: 'X')), baseline),
      isFalse,
    );
    expect(
      same(
        syncContent(table, row.copyWith(nitrateMgL: const Value(2))),
        baseline,
      ),
      isFalse,
    );
    expect(same(now, null), isFalse);

    final plan = planTarget<String>(
      sourceId: 's',
      targetKey: 'waters',
      upstream: [
        UpstreamRecord(recordId: 'w', row: 'w', content: now, nameKey: 'w'),
      ],
      records: {'w': KnownRecord(state: SyncState.linked, baseline: baseline)},
      rows: {
        syncLocalId('s', 'waters', 'w'): LocalRow(content: now, nameKey: 'w'),
      },
      used: const {},
      takenNameKeys: const {},
      complete: true,
      same: same.call,
    );
    expect(plan.records, isEmpty);
    expect(plan.counts, isEmpty);
  });
}
