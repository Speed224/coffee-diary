import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/import_exception.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:coffee_diary/core/export/zip.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/everything.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late AppDatabase db;
  late TestTransfer t;
  setUp(() {
    db = createTestDb();
    t = TestTransfer(db);
  });

  Future<String> dataJsonOf(File zip) async {
    final reader = await ZipReader.open(zip);
    final entry = reader.entries.singleWhere((e) => e.name == 'data.json');
    final bytes = await reader.read(entry, maxBytes: 64 << 20);
    await reader.close();
    return utf8.decode(bytes);
  }

  group('buildBackup', () {
    test('a ZIP with data.json and nothing left behind', () async {
      await Fixtures(db).everything();
      t.settings = nonDefaultSettings;
      final dir = Directory('${t.temp.path}/backup');
      final zip = await t.transfer.buildBackup(dir: dir);
      expect(
        await dataJsonOf(zip),
        await exportText(db, settings: nonDefaultSettings),
      );
      expect(dir.listSync().map((e) => e.path), [zip.path]);
    });
  });

  group('import, snapshot and undo', () {
    Future<File> incoming(void Function(Fixtures f)? _, String text) async {
      final file = File('${t.temp.path}/incoming.json')
        ..writeAsStringSync(text);
      return file;
    }

    test(
      'a snapshot is written before every import and undo restores it',
      () async {
        await Fixtures(db).everything();
        t.settings = nonDefaultSettings;
        final before = await exportText(db, settings: nonDefaultSettings);

        final other = createTestDb();
        await Fixtures(other).coffee(name: 'Imported');
        final text = await exportText(
          other,
          settings: const AppSettings(handedness: Handedness.centerRight),
        );
        final plan = await t.transfer.readImport(await incoming(null, text));
        await t.transfer.applyImport(plan, ImportMode.replace);

        expect(await t.transfer.snapshotDate(), isNotNull);
        expect((await db.select(db.coffees).get()).map((c) => c.name), [
          'Imported',
        ]);
        expect(t.settings.handedness, Handedness.centerRight);
        expect(t.published, [plan.settings]);
        expect(t.cancelled, 1);

        await t.transfer.undoLastImport();
        expect(await exportText(db, settings: nonDefaultSettings), before);
        expect(t.settings, nonDefaultSettings);
        expect(await t.stored(), nonDefaultSettings);
        // The undo swapped: the imported data is the new safety copy.
        expect(await t.transfer.snapshotDate(), isNotNull);
        expect(Directory('${t.support.path}/safety').listSync(), hasLength(1));
        await t.transfer.undoLastImport();
        expect((await db.select(db.coffees).get()).map((c) => c.name), [
          'Imported',
        ]);
        expect(t.settings.handedness, Handedness.centerRight);
      },
    );

    test('a restore from the backup location is remembered next to the '
        'snapshot: its undo says so, a later plain import clears it', () async {
      final other = createTestDb();
      await Fixtures(other).coffee(name: 'A');
      final plan = await t.transfer.readImport(
        await incoming(null, await exportText(other)),
      );
      await t.transfer.applyImport(plan, ImportMode.merge, restore: true);
      // A new instance on the same directories (the app restarted).
      final again = TestTransfer(db, root: t.root);
      expect(await again.transfer.undoLastImport(), isTrue);
      // Undoing the undo still names a restore.
      expect(await again.transfer.undoLastImport(), isTrue);
      await again.transfer.applyImport(plan, ImportMode.merge);
      expect(await again.transfer.undoLastImport(), isFalse);
    });

    test('a failed import keeps the previous snapshot and the data', () async {
      final other = createTestDb();
      await Fixtures(other).coffee(name: 'A');
      final good = await t.transfer.readImport(
        await incoming(null, await exportText(other)),
      );
      await t.transfer.applyImport(good, ImportMode.replace);
      final snapshot = File('${t.support.path}/safety/before-import.zip');
      final snapshotBytes = snapshot.readAsBytesSync();
      final before = await exportText(db);

      final bad = ImportPlan(
        sourceSchemaVersion: 5,
        exportedAt: null,
        appVersion: null,
        settings: const AppSettings(),
        rows: {
          ...good.rows,
          'brews': [
            Brew(
              id: 'ghost',
              methodId: 'method:v60',
              doseGrams: 15,
              pours: const [],
              brewedAt: DateTime.utc(2026),
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
          ],
          'brewLots': [
            const BrewLot(
              brewId: 'ghost',
              lotId: 'nope',
              grams: 15,
              position: 0,
            ),
          ],
        },
      );
      await expectLater(
        t.transfer.applyImport(bad, ImportMode.merge),
        throwsA(isA<ImportException>()),
      );
      expect(await exportText(db), before);
      expect(snapshot.readAsBytesSync(), snapshotBytes);
      expect(Directory('${t.support.path}/safety').listSync(), hasLength(1));
    });
  });
}
