import 'dart:io';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/import_exception.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:coffee_diary/core/export/zip.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value, driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/everything.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/photo_files.dart';
import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  /// A database with one coffee [id] that has [photo] (file written).
  Future<(TestTransfer, String)> withPhoto(
    String id,
    String photo, {
    int seed = 0,
    DateTime? updatedAt,
  }) async {
    final t = TestTransfer(createTestDb());
    writePhoto(t.photos, photo, jpegBytes(seed));
    await insertCoffee(t.db, id, photoPath: photo, updatedAt: updatedAt);
    return (t, await exportText(t.db, photos: t.photos));
  }

  group('export', () {
    test(
      'a ZIP has the referenced photos stored, sorted, after data.json',
      () async {
        final t = TestTransfer(createTestDb());
        writePhoto(t.photos, 'photos/b.jpg', jpegBytes(1));
        writePhoto(t.photos, 'photos/a.png', pngBytes());
        writePhoto(t.photos, 'photos/unused.jpg');
        await insertCoffee(t.db, 'c1', photoPath: 'photos/b.jpg');
        await insertCoffee(t.db, 'c2', photoPath: 'photos/a.png');
        await insertCoffee(t.db, 'c3', photoPath: 'photos/b.jpg');
        await insertCoffee(t.db, 'c4');

        final zip = await t.transfer.buildBackup(dir: t.temp);
        final reader = await ZipReader.open(zip);
        addTearDown(reader.close);
        expect(
          [for (final e in reader.entries) e.name],
          ['data.json', 'photos/a.png', 'photos/b.jpg'],
        );
        expect(reader.entries.first.method, 8);
        expect([for (final e in reader.entries.skip(1)) e.method], [0, 0]);
        final b = reader.entries.last;
        expect(await reader.read(b, maxBytes: 1 << 20), jpegBytes(1));
      },
    );

    test(
      'round trip through a ZIP is byte-identical, photos included',
      () async {
        final source = TestTransfer(createTestDb())
          ..settings = nonDefaultSettings;
        final ids = await Fixtures(source.db).everything();
        final one = writePhoto(source.photos, 'photos/one.jpg', jpegBytes(3));
        final two = writePhoto(source.photos, 'photos/two.png', pngBytes(9));
        for (final (id, path) in [
          (ids.coffeeFull, 'photos/one.jpg'),
          (ids.coffeeBare, 'photos/two.png'),
        ]) {
          await (source.db.update(source.db.coffees)
                ..where((c) => c.id.equals(id)))
              .write(CoffeesCompanion(photoPath: Value(path)));
        }
        final first = await exportText(
          source.db,
          settings: nonDefaultSettings,
          photos: source.photos,
        );
        expect(first, contains('"photoPath":"photos/one.jpg"'));
        final zip = await source.transfer.buildBackup(dir: source.temp);

        final target = TestTransfer(createTestDb());
        final plan = await target.transfer.readImport(zip);
        expect(plan.photos, {'photos/one.jpg', 'photos/two.png'});
        await target.transfer.applyImport(plan, ImportMode.replace);

        expect(
          await exportText(
            target.db,
            settings: nonDefaultSettings,
            photos: target.photos,
          ),
          first,
        );
        expect(
          target.photos.fileOf('photos/one.jpg').readAsBytesSync(),
          one.readAsBytesSync(),
        );
        expect(
          target.photos.fileOf('photos/two.png').readAsBytesSync(),
          two.readAsBytesSync(),
        );
        expect(photoFileNames(target.photos), {'one.jpg', 'two.png'});
        expect(
          Directory(target.photos.dir.path).listSync().whereType<Directory>(),
          isEmpty,
        );
      },
    );
  });

  group('apply', () {
    test(
      'replace moves every photo, keeps nothing stale, no staging left',
      () async {
        final (source, text) = await withPhoto('c1', 'photos/new.jpg', seed: 4);
        final zip = await source.transfer.buildBackup(dir: source.temp);
        expect(text, contains('new.jpg'));

        final target = TestTransfer(createTestDb());
        writePhoto(target.photos, 'photos/stale.jpg');
        await insertCoffee(target.db, 'old', photoPath: 'photos/stale.jpg');
        final pinned = target.photos.newPath();
        writePhoto(target.photos, pinned);

        final plan = await ImportReader(target.db).read(zip);
        await Importer(
          target.db,
          cancelReminders: () async {},
          janitor: target.janitor,
        ).apply(plan, ImportMode.replace);

        expect(photoFileNames(target.photos), {
          'new.jpg',
          pinned.substring('photos/'.length),
        });
        expect(
          target.photos.fileOf('photos/new.jpg').readAsBytesSync(),
          jpegBytes(4),
        );
        expect(target.photos.dir.listSync().whereType<Directory>(), isEmpty);
      },
    );
  });

  group('missing or corrupt photos', () {
    Future<List<Coffee>> coffees(AppDatabase db) =>
        (db.select(db.coffees)..orderBy([(c) => OrderingTerm.asc(c.id)])).get();

    test('export: a row whose photo file is gone is written without the '
        'path; the other rows and photos still go out', () async {
      final source = TestTransfer(createTestDb());
      writePhoto(source.photos, 'photos/ok.jpg', jpegBytes(1));
      await insertCoffee(source.db, 'a', photoPath: 'photos/ok.jpg');
      await insertCoffee(source.db, 'b', photoPath: 'photos/lost.jpg');
      final zip = await source.transfer.buildBackup(dir: source.temp);

      final target = TestTransfer(createTestDb());
      final plan = await target.transfer.readImport(zip);
      expect(plan.photos, {'photos/ok.jpg'});
      await target.transfer.applyImport(plan, ImportMode.replace);
      final rows = await coffees(target.db);
      expect(rows.map((c) => (c.id, c.photoPath)), [
        ('a', 'photos/ok.jpg'),
        ('b', null),
      ]);
      // The source keeps its own (dangling) path: export never edits data.
      expect((await coffees(source.db))[1].photoPath, 'photos/lost.jpg');
    });

    /// A backup ZIP of [source] whose photo entry is replaced by [photo]
    /// (null: left out).
    Future<File> zipWith(TestTransfer source, List<int>? photo) async {
      final text = await exportText(source.db, photos: source.photos);
      final file = File('${source.temp.path}/bad.zip');
      final zip = await ZipWriter.create(file);
      await zip.addBytes(dataJsonEntry, text.codeUnits);
      if (photo != null) await zip.addBytes('photos/p.jpg', photo);
      await zip.close();
      return file;
    }

    Future<TestTransfer> deviceWithData() async {
      final t = TestTransfer(createTestDb());
      writePhoto(t.photos, 'photos/mine.jpg', jpegBytes(7));
      await insertCoffee(t.db, 'mine', photoPath: 'photos/mine.jpg');
      return t;
    }

    test('import: a photo missing from the ZIP is refused and nothing on '
        'the device changes', () async {
      final (source, _) = await withPhoto('c1', 'photos/p.jpg');
      final zip = await zipWith(source, null);
      final target = await deviceWithData();
      await expectLater(
        target.transfer.readImport(zip),
        throwsA(
          isA<ImportException>().having(
            (e) => e.problem,
            'problem',
            ImportProblem.brokenReference,
          ),
        ),
      );
      expect((await coffees(target.db)).map((c) => c.id), ['mine']);
      expect(photoFileNames(target.photos), {'mine.jpg'});
    });

    for (final mode in ImportMode.values) {
      test('import (${mode.name}): a photo that is not an image rolls '
          'back, no staging is left', () async {
        final (source, _) = await withPhoto('c1', 'photos/p.jpg');
        final zip = await zipWith(source, List.filled(64, 0x41));
        final target = await deviceWithData();
        final plan = await target.transfer.readImport(zip);
        await expectLater(
          target.transfer.applyImport(plan, mode),
          throwsA(
            isA<ImportException>().having(
              (e) => e.problem,
              'problem',
              ImportProblem.invalidData,
            ),
          ),
        );
        expect((await coffees(target.db)).map((c) => c.id), ['mine']);
        expect(photoFileNames(target.photos), {'mine.jpg'});
        expect(target.photos.dir.listSync().whereType<Directory>(), isEmpty);
      });
    }
  });
}
