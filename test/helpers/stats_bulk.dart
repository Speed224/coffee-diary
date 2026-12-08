import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/utils/ids.dart';

import 'fixtures.dart';

/// Inserts [count] brews, one per hour from [start], over a few coffees,
/// bags and methods (a raw batch: 10,000 brews take well under a second).
///
/// Brews cycle over three bags (one without a price) and three methods; 2 in
/// 3 are rated (scores 5 to 9), 1 in 2 is timed. Used by the query
/// performance test and by the 2,000+-brew backup for the device check
/// (`test/tool/stats_backup_test.dart`).
Future<void> seedBulkBrews(AppDatabase db, int count, {DateTime? start}) async {
  final fx = Fixtures(db);
  final first = start ?? DateTime.utc(2025, 12, 1);
  const methods = ['method:v60', 'method:espresso', 'method:aeropress'];
  final lots = <String>[];
  for (var i = 0; i < 3; i++) {
    final c = await fx.coffee(name: 'Bulk coffee $i', roaster: 'Roaster $i');
    lots.add(await fx.lot(c, price: i == 2 ? null : 10.0 + i));
  }
  final stamp = fixtureTime.toIso8601String();
  final ids = <String>[];
  await db.batch((b) {
    for (var i = 0; i < count; i++) {
      final id = newId();
      ids.add(id);
      final at = first.add(Duration(hours: i));
      b.customStatement(
        'INSERT INTO brews (id, method_id, dose_grams, '
        'total_time_ms, pours, brewed_at, created_at, updated_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          id,
          methods[i % 3],
          15.0 + i % 4,
          i.isEven ? 90000 + i % 60000 : null,
          '[]',
          at.toIso8601String(), // dates are ISO-8601 text (ADR-0007)
          stamp,
          stamp,
        ],
      );
      b.customStatement(
        'INSERT INTO brew_lots (brew_id, lot_id, grams, position) '
        'VALUES (?, ?, ?, 0)',
        [id, lots[i % 3], 15.0 + i % 4],
      );
    }
    for (var i = 0; i < count; i++) {
      if (i % 3 == 0) continue;
      b.customStatement(
        'INSERT INTO ratings (brew_id, overall, created_at, updated_at) '
        'VALUES (?, ?, ?, ?)',
        [ids[i], 5 + i % 5, stamp, stamp],
      );
    }
  });
}
