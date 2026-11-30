import 'dart:io';

import 'package:coffee_diary/core/photos/photo_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/photo_files.dart';
import '../../helpers/temp_dir.dart';

void main() {
  late Directory root;
  late PhotoStore store;

  setUp(() {
    root = createTestDir();
    store = PhotoStore(root);
  });

  test('newPath has the photo shape, is unique, pinned and not created', () {
    final a = store.newPath();
    final b = store.newPath();
    expect(a, isNot(b));
    expect(PhotoStore.pathPattern.hasMatch(a), isTrue);
    expect(a, startsWith('photos/'));
    expect(a, endsWith('.jpg'));
    expect(store.isPinned(a), isTrue);
    expect(store.fileOf(a).existsSync(), isFalse);
    expect(store.dir.path, '${root.path}/photos');
    store.unpin(a);
    expect(store.isPinned(a), isFalse);
    expect(store.isPinned(b), isTrue);
  });

  test('fileOf only accepts the photo shape', () {
    expect(
      store.fileOf('photos/a-b_1.png').path,
      '${root.path}/photos/a-b_1.png',
    );
    for (final bad in [
      '../x.jpg',
      'photos/../x.jpg',
      'photos/a/b.jpg',
      'photos/x.gif',
      '/photos/x.jpg',
      'photos/.hidden.jpg',
      'photos/${'a' * 65}.jpg',
      '',
    ]) {
      expect(() => store.fileOf(bad), throwsArgumentError, reason: bad);
    }
  });

  test('exists is false for null, a bad path and a missing file', () async {
    expect(await store.exists(null), isFalse);
    expect(await store.exists('../x.jpg'), isFalse);
    expect(await store.exists('photos/a.jpg'), isFalse);
    writePhoto(store, 'photos/a.jpg');
    expect(await store.exists('photos/a.jpg'), isTrue);
  });

  test('delete removes the file, ignores a missing one and unpins', () async {
    final path = store.newPath();
    writePhoto(store, path);
    await store.delete(path);
    expect(store.fileOf(path).existsSync(), isFalse);
    expect(store.isPinned(path), isFalse);
    await store.delete(path);
  });
}
