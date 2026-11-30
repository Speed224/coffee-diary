import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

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

  test('the export keeps the milliseconds', () async {
    final db = createTestDb();
    await insert(db, 'A', DateTime.utc(2026, 3, 1, 12, 0, 0, 678));
    expect(
      await exportText(db),
      contains('"updatedAt":"2026-03-01T12:00:00.678Z"'),
    );
  });

  group('merge compares at milliseconds', () {
    /// Merges a file whose coffee was edited at [file] into a device row
    /// edited at [device]; returns the coffee name afterwards.
    Future<String> merged(DateTime device, DateTime file) async {
      final other = createTestDb();
      await insert(other, 'file', file);
      final text = await exportText(other);
      final db = createTestDb();
      await insert(db, 'device', device);
      final plan = await planOf(db, text);
      await Importer(
        db,
        cancelReminders: () async {},
      ).apply(plan, ImportMode.merge);
      return (await db.select(db.coffees).getSingle()).name;
    }

    test(
      'a device time with microseconds never loses to its own export',
      () async {
        final at = DateTime.utc(2026, 3, 1, 12, 0, 0, 500, 700);
        expect(
          await merged(at, DateTime.utc(2026, 3, 1, 12, 0, 0, 500)),
          'device',
        );
      },
    );
  });
}
