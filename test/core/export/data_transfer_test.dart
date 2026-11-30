import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/data_transfer.dart';
import 'package:coffee_diary/core/export/export_names.dart';
import 'package:coffee_diary/core/export/import_exception.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:coffee_diary/core/export/zip.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/widgets.dart' show Locale;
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

  group('file names (E3, local time)', () {
    test('exportStamp is yyyyMMdd-HHmm', () {
      expect(exportStamp(DateTime(2026, 3, 1, 9, 5)), '20260301-0905');
      expect(exportStamp(DateTime(2026, 12, 31, 23, 59)), '20261231-2359');
      expect(exportStamp(DateTime(987, 1, 2, 3, 4)), '09870102-0304');
    });

    test('backup and CSV names come from the stamp', () {
      final now = DateTime(2026, 3, 1, 9, 5);
      expect(backupFileName(now), 'coffee-diary-20260301-0905.zip');
      expect(brewsCsvFileName(now), 'coffee-diary-brews-20260301-0905.csv');
      final utc = DateTime.utc(2026, 3, 1, 9, 5);
      expect(
        backupFileName(utc),
        'coffee-diary-${exportStamp(utc.toLocal())}.zip',
      );
    });

    test('buildBackup uses the clock for the default name', () async {
      final local = DateTime(2026, 7, 4, 18, 30);
      final tt = TestTransfer(db, now: () => local);
      final file = await tt.transfer.buildBackup(
        dir: Directory('${tt.temp.path}/backup'),
      );
      expect(file.path, endsWith('/backup/coffee-diary-20260704-1830.zip'));
      final named = await tt.transfer.buildBackup(
        dir: Directory('${tt.temp.path}/backup'),
        fileName: 'coffee-diary-backup.zip',
      );
      expect(named.path, endsWith('/backup/coffee-diary-backup.zip'));
    });
  });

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

    test('replaces an existing file of the same name', () async {
      final dir = Directory('${t.temp.path}/backup');
      await t.transfer.buildBackup(dir: dir, fileName: 'b.zip');
      await Fixtures(db).coffee(name: 'Later');
      final again = await t.transfer.buildBackup(dir: dir, fileName: 'b.zip');
      expect(await dataJsonOf(again), contains('Later'));
      expect(dir.listSync(), hasLength(1));
    });
  });

  group('exports directory', () {
    test(
      'newExportFile empties <temp>/exports and returns a new path',
      () async {
        final dir = Directory('${t.temp.path}/exports')..createSync();
        File('${dir.path}/old.zip').writeAsStringSync('old');
        Directory('${dir.path}/sub').createSync();
        final file = await t.transfer.newExportFile('new.csv');
        expect(file.path, '${dir.path}/new.csv');
        expect(file.existsSync(), isFalse);
        expect(dir.listSync(), isEmpty);
      },
    );

    test(
      'the CSV export goes to exports/ with the E3 name, oldest first',
      () async {
        final f = Fixtures(db);
        await f.brew(null, 16, brewedAt: DateTime.utc(2026, 3, 2));
        await f.brew(null, 15, brewedAt: DateTime.utc(2026, 3, 1));
        final tt = TestTransfer(db, now: () => DateTime(2026, 3, 5, 7, 8));
        final file = await tt.transfer.buildBrewsCsv(
          lookupAppLocalizations(const Locale('en')),
        );
        expect(
          file.path,
          '${tt.temp.path}/exports/coffee-diary-brews-20260305-0708.csv',
        );
        final lines = file.readAsStringSync().split('\r\n');
        expect(file.readAsBytesSync().take(3), [0xEF, 0xBB, 0xBF]);
        expect(lines.first, startsWith('Brewed at,'));
        expect(lines[1], contains(',15,'));
        expect(lines[2], contains(',16,'));
        expect(lines.last, isEmpty);
      },
    );

    test('deliver shares or saves', () async {
      final file = File('${t.temp.path}/x.zip')..writeAsStringSync('x');
      expect(
        await t.transfer.deliver(
          file,
          ExportDestination.share,
          'application/zip',
        ),
        isTrue,
      );
      expect(t.files.shared, [file]);
      t.files.saveResult = false;
      expect(
        await t.transfer.deliver(
          file,
          ExportDestination.saveAs,
          'application/zip',
        ),
        isFalse,
      );
      expect(t.files.saved, ['x.zip']);
    });
  });

  group('import, snapshot and undo', () {
    Future<File> incoming(void Function(Fixtures f)? _, String text) async {
      final file = File('${t.temp.path}/incoming.json')
        ..writeAsStringSync(text);
      return file;
    }

    test('nothing to undo at first', () async {
      expect(await t.transfer.snapshotDate(), isNull);
      await expectLater(
        t.transfer.undoLastImport(),
        throwsA(
          isA<ImportException>().having(
            (e) => e.problem,
            'problem',
            ImportProblem.failed,
          ),
        ),
      );
    });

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
          settings: const AppSettings(handedness: Handedness.center),
        );
        final plan = await t.transfer.readImport(await incoming(null, text));
        await t.transfer.applyImport(plan, ImportMode.replace);

        expect(await t.transfer.snapshotDate(), isNotNull);
        expect((await db.select(db.coffees).get()).map((c) => c.name), [
          'Imported',
        ]);
        expect(t.settings.handedness, Handedness.center);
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
        expect(t.settings.handedness, Handedness.center);
      },
    );

    test('a failed undo keeps the safety copy', () async {
      await Fixtures(db).coffee(name: 'Mine');
      final other = createTestDb();
      await Fixtures(other).coffee(name: 'Theirs');
      final plan = await t.transfer.readImport(
        await incoming(null, await exportText(other)),
      );
      await t.transfer.applyImport(plan, ImportMode.merge);
      final snapshot = File('${t.support.path}/safety/before-import.zip');
      final bytes = snapshot.readAsBytesSync();
      snapshot.writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
      await expectLater(
        t.transfer.undoLastImport(),
        throwsA(isA<ImportException>()),
      );
      expect(snapshot.existsSync(), isTrue);
      expect(Directory('${t.support.path}/safety').listSync(), hasLength(1));
      expect((await db.select(db.coffees).get()), hasLength(2));
    });

    test('a merge snapshots too and does not publish settings', () async {
      await Fixtures(db).coffee(name: 'Mine');
      final other = createTestDb();
      await Fixtures(other).coffee(name: 'Theirs');
      final plan = await t.transfer.readImport(
        await incoming(
          null,
          await exportText(other, settings: nonDefaultSettings),
        ),
      );
      await t.transfer.applyImport(plan, ImportMode.merge);
      expect(t.published, isEmpty);
      expect((await db.select(db.coffees).get()).map((c) => c.name).toSet(), {
        'Mine',
        'Theirs',
      });
      final snapshot = File('${t.support.path}/safety/before-import.zip');
      expect(await dataJsonOf(snapshot), contains('Mine'));
      expect(await dataJsonOf(snapshot), isNot(contains('Theirs')));
      await t.transfer.undoLastImport();
      expect((await db.select(db.coffees).get()).map((c) => c.name), ['Mine']);
    });

    test('each import overwrites the previous snapshot', () async {
      final other = createTestDb();
      await Fixtures(other).coffee(name: 'A');
      final planA = await t.transfer.readImport(
        await incoming(null, await exportText(other)),
      );
      await t.transfer.applyImport(planA, ImportMode.replace);
      await t.transfer.applyImport(planA, ImportMode.merge);
      // The snapshot is the data before the second import, which has 'A'.
      final snapshot = File('${t.support.path}/safety/before-import.zip');
      expect(await dataJsonOf(snapshot), contains('"name":"A"'));
      expect(Directory('${t.support.path}/safety').listSync(), hasLength(1));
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
              lotId: 'nope',
              methodId: 'method:v60',
              doseGrams: 15,
              pourMarksMs: const [],
              brewedAt: DateTime.utc(2026),
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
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
