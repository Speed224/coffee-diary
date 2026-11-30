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

    test('a save that commits then unpins is not swept', () async {
      final path = store.newPath();
      writePhoto(store, path);
      await insertCoffee(db, 'c1', photoPath: path);
      store.unpin(path);
      expect(await janitor.sweep(), 0);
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

    test('pins are per store instance (a restart forgets them)', () async {
      final path = store.newPath();
      writePhoto(store, path);
      final restarted = PhotoJanitor(db, PhotoStore(root));
      expect(await restarted.sweep(), 1);
    });

    test('two sweeps in a row, and at the same time, are harmless', () async {
      writePhoto(store, 'photos/old.jpg');
      writePhoto(store, 'photos/old2.jpg');
      final results = await Future.wait([janitor.sweep(), janitor.sweep()]);
      expect(results.reduce((a, b) => a + b), greaterThanOrEqualTo(2));
      expect(photoFileNames(store), isEmpty);
      expect(await janitor.sweep(), 0);
    });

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

  group('staging and captures', () {
    test('several staging folders with nested content all go', () async {
      for (final n in ['.staging-1', '.staging-abc']) {
        final d = Directory('${store.dir.path}/$n/photos')
          ..createSync(recursive: true);
        File('${d.path}/a.jpg').writeAsBytesSync(jpegBytes());
      }
      File('${store.dir.path}/.staging-file').writeAsStringSync('a file');
      await janitor.sweep();
      expect(store.dir.listSync().map((e) => e.path.split('/').last), [
        '.staging-file',
      ]);
    });

    test('an empty or missing captures folder is fine', () async {
      final missing = Directory('${root.path}/nope');
      expect(await PhotoJanitor(db, store, captures: missing).sweep(), 0);
      expect(missing.existsSync(), isFalse);
    });

    test('captures are emptied including sub folders', () async {
      final captures = Directory('${root.path}/captures/deep')
        ..createSync(recursive: true);
      File('${captures.path}/x.jpg').writeAsBytesSync(jpegBytes());
      File('${root.path}/captures/y.png').writeAsBytesSync(pngBytes());
      await PhotoJanitor(db, store, captures: captures.parent).sweep();
      expect(captures.parent.existsSync(), isTrue);
      expect(captures.parent.listSync(), isEmpty);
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

    test(
      'a link to a folder named like a staging folder keeps the target',
      () async {
        final outside = Directory('${root.path}/outside')..createSync();
        File('${outside.path}/keep.jpg').writeAsBytesSync(jpegBytes());
        store.dir.createSync(recursive: true);
        Link('${store.dir.path}/.staging-link').createSync(outside.path);
        await janitor.sweep();
        expect(File('${outside.path}/keep.jpg').existsSync(), isTrue);
      },
    );

    test('a link in the captures folder keeps its target', () async {
      final outside = File('${root.path}/precious.jpg')
        ..writeAsBytesSync(jpegBytes());
      final captures = Directory('${root.path}/captures')..createSync();
      Link('${captures.path}/l.jpg').createSync(outside.path);
      await PhotoJanitor(db, store, captures: captures).sweep();
      expect(outside.existsSync(), isTrue);
    });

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

    test('the three extensions are all swept', () async {
      for (final n in ['a.jpg', 'b.jpeg', 'c.png']) {
        writePhoto(store, 'photos/$n');
      }
      expect(await janitor.sweep(), 3);
    });
  });

  group('PhotoStore', () {
    test('a path pins until unpinned; pinned is a snapshot', () {
      final p = store.newPath();
      final snapshot = store.pinned;
      store.unpin(p);
      expect(snapshot, contains(p));
      expect(store.pinned, isNot(contains(p)));
    });

    test('fileOf rejects uppercase extensions and trailing junk', () {
      for (final bad in ['photos/a.JPG', 'photos/a.jpg ', 'photos/a.jpg\n']) {
        expect(() => store.fileOf(bad), throwsArgumentError, reason: bad);
      }
    });

    test('delete rejects a bad path and unpins nothing', () async {
      final p = store.newPath();
      await expectLater(store.delete('../x.jpg'), throwsArgumentError);
      expect(store.isPinned(p), isTrue);
    });

    test('newPath creates the folder', () {
      expect(store.dir.existsSync(), isFalse);
      store.newPath();
      expect(store.dir.existsSync(), isTrue);
    });
  });
}
