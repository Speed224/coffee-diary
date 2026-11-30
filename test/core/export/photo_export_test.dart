import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/export_tables.dart';
import 'package:coffee_diary/core/export/import_exception.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:coffee_diary/core/export/zip.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/everything.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/photo_files.dart';
import '../../helpers/temp_dir.dart';
import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  Future<void> expectProblem(
    Future<Object?> Function() run,
    ImportProblem problem,
  ) => expectLater(
    run(),
    throwsA(
      isA<ImportException>().having((e) => e.problem, 'problem', problem),
    ),
  );

  /// A ZIP with [json] text, [photos] stored by entry name.
  Future<File> zipOf(String json, Map<String, List<int>> photos) async {
    final file = File('${createTestDir().path}/in.zip');
    final zip = await ZipWriter.create(file);
    await zip.addBytes(dataJsonEntry, utf8.encode(json));
    for (final e in photos.entries) {
      await zip.addBytes(e.key, e.value, deflate: false);
    }
    await zip.close();
    return file;
  }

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

  test('photoColumns lists every photo_path column of the database', () {
    final db = createTestDb();
    final found = {
      for (final t in exportTables)
        for (final c in t.table(db).$columns)
          if (c.name == 'photo_path') '${t.key}.${jsonName(c.name)}',
    };
    expect({for (final c in photoColumns) '${c.tableKey}.${c.jsonKey}'}, found);
    expect(found, {'coffees.photoPath'});
  });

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

  group('read', () {
    test('a path that is not a photo path is invalid data', () async {
      final (t, text) = await withPhoto('c1', 'photos/a.jpg');
      for (final bad in ['../x.jpg', 'photos/a.gif', 'photos/a/b.jpg', 5]) {
        final edited = text.replaceFirst(
          '"photoPath":"photos/a.jpg"',
          '"photoPath":${jsonEncode(bad)}',
        );
        final zip = await zipOf(edited, {'photos/a.jpg': jpegBytes()});
        await expectProblem(
          () => ImportReader(t.db).read(zip),
          ImportProblem.invalidData,
        );
      }
    });

    test('a photo that is not in the ZIP is a broken reference', () async {
      final (t, text) = await withPhoto('c1', 'photos/a.jpg');
      final zip = await zipOf(text, {'photos/other.jpg': jpegBytes()});
      await expectProblem(
        () => ImportReader(t.db).read(zip),
        ImportProblem.brokenReference,
      );
    });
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

    test('undo restores the photos the import removed', () async {
      final (source, _) = await withPhoto('c1', 'photos/theirs.jpg', seed: 5);
      final zip = await source.transfer.buildBackup(dir: source.temp);

      final target = TestTransfer(createTestDb());
      writePhoto(target.photos, 'photos/mine.jpg', jpegBytes(8));
      await insertCoffee(target.db, 'm', photoPath: 'photos/mine.jpg');
      final plan = await target.transfer.readImport(zip);
      await target.transfer.applyImport(plan, ImportMode.replace);
      expect(photoFileNames(target.photos), {'theirs.jpg'});

      await target.transfer.undoLastImport();
      expect(photoFileNames(target.photos), {'mine.jpg'});
      expect(
        target.photos.fileOf('photos/mine.jpg').readAsBytesSync(),
        jpegBytes(8),
      );
      final coffee = await target.db.select(target.db.coffees).getSingle();
      expect(coffee.photoPath, 'photos/mine.jpg');
    });
  });
}
