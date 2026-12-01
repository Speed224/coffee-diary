import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_db.dart';

/// Answers Arturo's question: does drift (`store_date_time_values_as_text`)
/// keep milliseconds, and what does that mean for the merge comparison of
/// `updatedAt`, which compares at millisecond precision (the export's)?
void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  Future<void> insert(AppDatabase db, String name, DateTime at) => db
      .into(db.coffees)
      .insert(
        CoffeesCompanion.insert(
          id: 'c1',
          name: name,
          createdAt: DateTime.utc(2026),
          updatedAt: at,
        ),
      );

  test('the database keeps milliseconds of DateTime columns', () async {
    final db = createTestDb();
    final at = DateTime.utc(2026, 3, 1, 12, 0, 0, 678);
    await insert(db, 'A', at);
    final row = await db.select(db.coffees).getSingle();
    expect(row.updatedAt.isUtc, isTrue);
    expect(row.updatedAt.millisecond, 678);
    expect(row.updatedAt, at);
    // Stored as ISO text, not as unix seconds.
    final raw = await db
        .customSelect('SELECT updated_at AS u FROM coffees')
        .getSingle();
    expect(raw.data['u'], isA<String>());
    expect(raw.data['u'], contains('678'));
  });
}
