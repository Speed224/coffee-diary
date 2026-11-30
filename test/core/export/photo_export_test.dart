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

    test('a photo whose file is missing is exported as null', () async {
      final t = TestTransfer(createTestDb());
      await insertCoffee(t.db, 'c1', photoPath: 'photos/gone.jpg');
      final text = await exportText(t.db, photos: t.photos);
      expect(text, isNot(contains('gone.jpg')));
      expect(text, contains('"photoPath":null'));
      final zip = await t.transfer.buildBackup(dir: t.temp);
      final reader = await ZipReader.open(zip);
      addTearDown(reader.close);
      expect(reader.entries.map((e) => e.name), ['data.json']);
    });

    test('without a store every photo is exported as null', () async {
      final t = TestTransfer(createTestDb());
      writePhoto(t.photos, 'photos/a.jpg');
      await insertCoffee(t.db, 'c1', photoPath: 'photos/a.jpg');
      expect(await exportText(t.db), isNot(contains('photos/a.jpg')));
    });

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
    test('a bare data.json carries no photos: the path becomes null', () async {
      final (t, text) = await withPhoto('c1', 'photos/a.jpg');
      expect(text, contains('photos/a.jpg'));
      final plan = await planOf(t.db, text);
      expect(plan.photos, isEmpty);
      expect(plan.source, isNotNull);
      expect((plan.rows['coffees']!.single as Coffee).photoPath, isNull);
    });

    test('bare-file merge keeps the device photo of a row it wins', () async {
      final older = DateTime.utc(2026, 3, 1);
      final newer = DateTime.utc(2026, 4, 1);
      final (source, text) = await withPhoto(
        'win',
        'photos/theirs.jpg',
        updatedAt: newer,
      );
      await insertCoffee(source.db, 'fresh', updatedAt: newer);
      final bare = await exportText(source.db, photos: source.photos);

      final target = TestTransfer(createTestDb());
      writePhoto(target.photos, 'photos/mine.jpg', jpegBytes(5));
      await insertCoffee(
        target.db,
        'win',
        photoPath: 'photos/mine.jpg',
        updatedAt: older,
      );
      final plan = await planOf(target.db, bare);
      await Importer(
        target.db,
        cancelReminders: () async {},
        janitor: target.janitor,
      ).apply(plan, ImportMode.merge);

      final rows = {
        for (final c in await target.db.select(target.db.coffees).get())
          c.id: c.photoPath,
      };
      expect(rows, {'win': 'photos/mine.jpg', 'fresh': null});
      expect(photoFileNames(target.photos), {'mine.jpg'});
      expect(text, contains('theirs.jpg'));
    });

    test('bare-file replace sets the photo columns to null', () async {
      final (source, _) = await withPhoto('c1', 'photos/a.jpg');
      final bare = await exportText(source.db, photos: source.photos);
      final target = TestTransfer(createTestDb());
      writePhoto(target.photos, 'photos/mine.jpg');
      await insertCoffee(target.db, 'c1', photoPath: 'photos/mine.jpg');
      final plan = await planOf(target.db, bare);
      await Importer(
        target.db,
        cancelReminders: () async {},
        janitor: target.janitor,
      ).apply(plan, ImportMode.replace);
      final rows = await target.db.select(target.db.coffees).get();
      expect(rows.single.photoPath, isNull);
      expect(photoFileNames(target.photos), isEmpty);
    });

    test('a v5 file has no photo path', () async {
      final text = File('test/fixtures/export/v5.json').readAsStringSync();
      final plan = await planOf(createTestDb(), text);
      for (final c in plan.rows['coffees']!.cast<Coffee>()) {
        expect(c.photoPath, isNull);
      }
      expect(plan.sourceSchemaVersion, 5);
    });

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

    test('a photo larger than the limit is too large', () async {
      final (t, text) = await withPhoto('c1', 'photos/a.jpg');
      final big = List<int>.filled(maxPhotoBytes + 1, 0);
      final zip = await zipOf(text, {'photos/a.jpg': big});
      await expectProblem(
        () => ImportReader(t.db).read(zip),
        ImportProblem.tooLarge,
      );
    });

    test('photos nobody references are ignored', () async {
      final (t, text) = await withPhoto('c1', 'photos/a.jpg');
      final zip = await zipOf(text, {
        'photos/a.jpg': jpegBytes(),
        'photos/extra.jpg': jpegBytes(1),
      });
      final plan = await ImportReader(t.db).read(zip);
      expect(plan.photos, {'photos/a.jpg'});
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

    test(
      'merge moves only the winners photos and keeps an existing file',
      () async {
        final older = DateTime.utc(2026, 1, 1);
        final newer = DateTime.utc(2026, 6, 1);
        final source = TestTransfer(createTestDb());
        writePhoto(source.photos, 'photos/lose.jpg', jpegBytes(1));
        writePhoto(source.photos, 'photos/win.jpg', jpegBytes(2));
        writePhoto(source.photos, 'photos/same.jpg', jpegBytes(3));
        await insertCoffee(
          source.db,
          'loser',
          photoPath: 'photos/lose.jpg',
          updatedAt: older,
        );
        await insertCoffee(
          source.db,
          'fresh',
          photoPath: 'photos/win.jpg',
          updatedAt: older,
        );
        await insertCoffee(
          source.db,
          'upd',
          photoPath: 'photos/same.jpg',
          updatedAt: newer,
        );
        final zip = await source.transfer.buildBackup(dir: source.temp);

        final target = TestTransfer(createTestDb());
        await insertCoffee(target.db, 'loser', updatedAt: newer);
        await insertCoffee(target.db, 'upd', updatedAt: older);
        writePhoto(target.photos, 'photos/same.jpg', jpegBytes(99));
        writePhoto(target.photos, 'photos/orphan.jpg');
        final plan = await ImportReader(target.db).read(zip);
        await Importer(
          target.db,
          cancelReminders: () async {},
          janitor: target.janitor,
        ).apply(plan, ImportMode.merge);

        expect(photoFileNames(target.photos), {'win.jpg', 'same.jpg'});
        expect(
          target.photos.fileOf('photos/same.jpg').readAsBytesSync(),
          jpegBytes(99),
        );
        final rows = {
          for (final c in await target.db.select(target.db.coffees).get())
            c.id: c.photoPath,
        };
        expect(rows, {
          'loser': null,
          'fresh': 'photos/win.jpg',
          'upd': 'photos/same.jpg',
        });
      },
    );

    test(
      'a staged file that is not an image refuses the import untouched',
      () async {
        final (source, text) = await withPhoto('c1', 'photos/a.jpg');
        final zip = await zipOf(text, {
          'photos/a.jpg': utf8.encode('<html>not a photo</html>'),
        });
        final target = TestTransfer(createTestDb());
        writePhoto(target.photos, 'photos/keep.jpg');
        await insertCoffee(target.db, 'mine', photoPath: 'photos/keep.jpg');
        final plan = await ImportReader(target.db).read(zip);
        expect(plan.photos, {'photos/a.jpg'});

        await expectLater(
          Importer(
            target.db,
            cancelReminders: () async {},
            janitor: target.janitor,
          ).apply(plan, ImportMode.replace),
          throwsA(
            isA<ImportException>()
                .having((e) => e.problem, 'problem', ImportProblem.invalidData)
                .having((e) => e.table, 'table', 'photos')
                .having((e) => e.row, 'row', 'photos/a.jpg'),
          ),
        );
        expect(photoFileNames(target.photos), {'keep.jpg'});
        expect(target.photos.dir.listSync().whereType<Directory>(), isEmpty);
        expect(await target.db.select(target.db.coffees).get(), hasLength(1));
      },
    );

    test('a failure before the commit removes the staging folder', () async {
      final (source, _) = await withPhoto('c1', 'photos/a.jpg');
      final zip = await source.transfer.buildBackup(dir: source.temp);
      final target = TestTransfer(createTestDb());
      final plan = await ImportReader(target.db).read(zip);
      await expectProblem(
        () => Importer(
          target.db,
          cancelReminders: () async => throw Exception('boom'),
          janitor: target.janitor,
        ).apply(plan, ImportMode.replace),
        ImportProblem.failed,
      );
      expect(photoFileNames(target.photos), isEmpty);
      expect(target.photos.dir.listSync().whereType<Directory>(), isEmpty);
      expect(await target.db.select(target.db.coffees).get(), isEmpty);
    });

    test(
      'a photo file that vanished from the file breaks the apply cleanly',
      () async {
        final (source, _) = await withPhoto('c1', 'photos/a.jpg');
        final zip = await source.transfer.buildBackup(dir: source.temp);
        final target = TestTransfer(createTestDb());
        final plan = await ImportReader(target.db).read(zip);
        zip.deleteSync();
        await expectLater(
          Importer(
            target.db,
            cancelReminders: () async {},
            janitor: target.janitor,
          ).apply(plan, ImportMode.replace),
          throwsA(isA<ImportException>()),
        );
        expect(
          target.photos.dir.existsSync()
              ? photoFileNames(target.photos)
              : <String>{},
          isEmpty,
        );
      },
    );

    test('a bare file merge sweeps unreferenced photos too', () async {
      final target = TestTransfer(createTestDb());
      writePhoto(target.photos, 'photos/orphan.jpg');
      final plan = await planOf(target.db, await exportText(target.db));
      await Importer(
        target.db,
        cancelReminders: () async {},
        janitor: target.janitor,
      ).apply(plan, ImportMode.merge);
      expect(photoFileNames(target.photos), isEmpty);
    });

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

    test('a plan with photos and no store fails', () async {
      final (source, _) = await withPhoto('c1', 'photos/a.jpg');
      final zip = await source.transfer.buildBackup(dir: source.temp);
      final target = createTestDb();
      final plan = await ImportReader(target).read(zip);
      await expectProblem(
        () => Importer(
          target,
          cancelReminders: () async {},
        ).apply(plan, ImportMode.replace),
        ImportProblem.failed,
      );
    });
  });
}
