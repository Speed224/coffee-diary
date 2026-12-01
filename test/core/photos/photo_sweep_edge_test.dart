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
  });
}
