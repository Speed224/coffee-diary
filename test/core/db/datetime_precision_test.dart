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

  test('even microseconds are kept (ISO text, not epoch seconds)', () async {
    final db = createTestDb();
    final at = DateTime.utc(2026, 3, 1, 12, 0, 0, 1, 500);
    await insert(db, 'A', at);
    final row = await db.select(db.coffees).getSingle();
    expect(row.updatedAt, at);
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

    test('different seconds: the later one wins', () async {
      expect(
        await merged(
          DateTime.utc(2026, 3, 1, 12, 0, 0, 950),
          DateTime.utc(2026, 3, 1, 12, 0, 1, 50),
        ),
        'file',
      );
      expect(
        await merged(
          DateTime.utc(2026, 3, 1, 12, 0, 1, 50),
          DateTime.utc(2026, 3, 1, 12, 0, 0, 950),
        ),
        'device',
      );
    });

    test('same second, file later by milliseconds: the file wins', () async {
      expect(
        await merged(
          DateTime.utc(2026, 3, 1, 12, 0, 0, 100),
          DateTime.utc(2026, 3, 1, 12, 0, 0, 900),
        ),
        'file',
      );
    });

    test('rows 1 ms apart compare correctly', () async {
      final base = DateTime.utc(2026, 3, 1, 12, 0, 0, 500);
      expect(
        await merged(base, base.add(const Duration(milliseconds: 1))),
        'file',
      );
      expect(
        await merged(base.add(const Duration(milliseconds: 1)), base),
        'device',
      );
      expect(await merged(base, base), 'device');
    });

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
