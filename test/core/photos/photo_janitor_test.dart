import 'dart:io';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/photos/photo_janitor.dart';
import 'package:coffee_diary/core/photos/photo_store.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/photo_files.dart';
import '../../helpers/temp_dir.dart';
import '../../helpers/test_db.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late AppDatabase db;
  late Directory root;
  late Directory captures;
  late PhotoStore store;
  late PhotoJanitor janitor;

  setUp(() {
    db = createTestDb();
    root = createTestDir();
    captures = Directory('${root.path}/captures')..createSync();
    store = PhotoStore(root);
    janitor = PhotoJanitor(db, store, captures: captures);
  });

  test('referenced is the union of the photo columns', () async {
    await insertCoffee(db, 'a', photoPath: 'photos/a.jpg');
    await insertCoffee(db, 'b', photoPath: 'photos/a.jpg');
    await insertCoffee(db, 'c', photoPath: 'photos/c.png');
    await insertCoffee(db, 'd');
    expect(await janitor.referenced(), {'photos/a.jpg', 'photos/c.png'});
  });

  test('release keeps referenced and pinned files, deletes the rest', () async {
    await insertCoffee(db, 'a', photoPath: 'photos/used.jpg');
    writePhoto(store, 'photos/used.jpg');
    writePhoto(store, 'photos/old.jpg');
    final pinned = store.newPath();
    writePhoto(store, pinned);

    await janitor.release('photos/used.jpg');
    await janitor.release(pinned);
    expect(photoFileNames(store), contains('used.jpg'));
    expect(store.fileOf(pinned).existsSync(), isTrue);

    await janitor.release('photos/old.jpg');
    expect(photoFileNames(store), isNot(contains('old.jpg')));

    store.unpin(pinned);
    await janitor.release(pinned);
    expect(store.fileOf(pinned).existsSync(), isFalse);

    await janitor.release(null);
    await janitor.release('../x.jpg');
    await janitor.release('photos/missing.jpg');
  });

  test('sweep deletes orphans, staging folders and captures only', () async {
    await insertCoffee(db, 'a', photoPath: 'photos/used.jpg');
    writePhoto(store, 'photos/used.jpg');
    writePhoto(store, 'photos/orphan.jpg');
    writePhoto(store, 'photos/orphan2.png');
    final pinned = store.newPath();
    writePhoto(store, pinned);
    File('${store.dir.path}/notes.txt').writeAsStringSync('keep');
    File('${store.dir.path}/.hidden.jpg').writeAsStringSync('keep');
    Directory('${store.dir.path}/.staging-1').createSync();
    File('${store.dir.path}/.staging-1/x.jpg').writeAsBytesSync(jpegBytes());
    Directory('${store.dir.path}/other').createSync();
    File('${captures.path}/raw.jpg').writeAsBytesSync(jpegBytes());

    expect(await janitor.sweep(), 2);

    expect(photoFileNames(store), {
      'used.jpg',
      pinned.substring('photos/'.length),
      'notes.txt',
      '.hidden.jpg',
    });
    expect(Directory('${store.dir.path}/.staging-1').existsSync(), isFalse);
    expect(Directory('${store.dir.path}/other').existsSync(), isTrue);
    expect(captures.existsSync(), isTrue);
    expect(captures.listSync(), isEmpty);
  });

  test('sweep without a photos folder or captures is a no-op', () async {
    expect(await PhotoJanitor(db, store).sweep(), 0);
  });

  test('sweep never follows a link out of the folder', () async {
    final outside = Directory('${root.path}/outside')..createSync();
    File('${outside.path}/keep.jpg').writeAsBytesSync(jpegBytes());
    store.dir.createSync(recursive: true);
    Link('${store.dir.path}/.staging-9').createSync(outside.path);
    await janitor.sweep();
    expect(File('${outside.path}/keep.jpg').existsSync(), isTrue);
  });
}
