import 'dart:io';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/photos/photo_janitor.dart';
import 'package:coffee_diary/core/photos/photo_store.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/photo_files.dart';
import '../../helpers/temp_dir.dart';
import '../../helpers/test_db.dart';

/// Edge cases of the store and the janitor (T1): races between pins and the
/// sweep, staging cleanup, links and names that are not photos.
void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late AppDatabase db;
  late Directory root;
  late PhotoStore store;
  late PhotoJanitor janitor;

  setUp(() {
    db = createTestDb();
    root = createTestDir();
    store = PhotoStore(root);
    janitor = PhotoJanitor(db, store);
  });

  group('pins and the sweep', () {
    test('a file pinned while the sweep runs survives', () async {
      // A save in progress: the file is written and pinned, the row is not
      // inserted yet. The sweep starts at the same time.
      final path = store.newPath();
      writePhoto(store, path);
      final sweep = janitor.sweep();
      await sweep;
      expect(store.fileOf(path).existsSync(), isTrue);
    });

    test(
      'a discarded form: unpin without a row, the next sweep deletes',
      () async {
        final path = store.newPath();
        writePhoto(store, path);
        expect(await janitor.sweep(), 0);
        store.unpin(path);
        expect(await janitor.sweep(), 1);
        expect(store.fileOf(path).existsSync(), isFalse);
      },
    );

    test('release of a file that a row still uses never deletes it', () async {
      await insertCoffee(db, 'a', photoPath: 'photos/shared.jpg');
      await insertCoffee(db, 'b', photoPath: 'photos/shared.jpg');
      writePhoto(store, 'photos/shared.jpg');
      await db.delete(db.coffees).go();
      await insertCoffee(db, 'b', photoPath: 'photos/shared.jpg');
      await janitor.release('photos/shared.jpg');
      expect(store.fileOf('photos/shared.jpg').existsSync(), isTrue);
    });
  });

  group('links and foreign names', () {
    test(
      'a link named like a photo is not followed nor its target deleted',
      () async {
        final outside = File('${root.path}/outside.jpg')
          ..writeAsBytesSync(jpegBytes());
        store.dir.createSync(recursive: true);
        Link('${store.dir.path}/link.jpg').createSync(outside.path);
        await janitor.sweep();
        expect(outside.existsSync(), isTrue);
        expect(outside.readAsBytesSync(), jpegBytes());
      },
    );

    test('names that are not photos are never touched', () async {
      store.dir.createSync(recursive: true);
      final names = [
        'notes.txt',
        'a.gif',
        'a.JPG',
        '.hidden.png',
        'a b.jpg',
        '${'x' * 65}.jpg',
        'a.jpg.bak',
        'photo',
      ];
      for (final n in names) {
        File('${store.dir.path}/$n').writeAsStringSync('keep');
      }
      Directory('${store.dir.path}/folder.jpg').createSync();
      expect(await janitor.sweep(), 0);
      expect(photoFileNames(store), names.toSet());
      expect(Directory('${store.dir.path}/folder.jpg').existsSync(), isTrue);
    });

    test('files outside photos/ are never touched', () async {
      File('${root.path}/data.json').writeAsStringSync('{}');
      File('${root.path}/stray.jpg').writeAsBytesSync(jpegBytes());
      writePhoto(store, 'photos/orphan.jpg');
      await janitor.sweep();
      expect(File('${root.path}/data.json').existsSync(), isTrue);
      expect(File('${root.path}/stray.jpg').existsSync(), isTrue);
    });
  });
}
