import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/photos/photo_janitor.dart';
import 'package:coffee_diary/core/photos/photo_store.dart';
import 'package:coffee_diary/features/stock/data/coffees_repository.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/photo_files.dart';
import '../../helpers/temp_dir.dart';
import '../../helpers/test_db.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late AppDatabase db;
  late PhotoStore store;
  late CoffeesRepository repo;

  setUp(() {
    db = createTestDb();
    store = PhotoStore(createTestDir());
    repo = CoffeesRepository(db, photos: PhotoJanitor(db, store));
  });

  String newPhoto() {
    final path = store.newPath();
    writePhoto(store, path);
    return path;
  }

  Future<String?> photoOf(String id) async =>
      (await repo.watch(id).first)!.coffee.photoPath;

  test('create stores the photo path and unpins it', () async {
    final path = newPhoto();
    final id = await repo.create(CoffeeDraft(name: 'A', photoPath: path));
    expect(await photoOf(id), path);
    expect(store.isPinned(path), isFalse);
    expect(store.fileOf(path).existsSync(), isTrue);
  });

  test('a draft without a photo has none', () async {
    final id = await repo.create(const CoffeeDraft(name: 'A'));
    expect(await photoOf(id), isNull);
  });

  test('a bad photo path is refused', () async {
    for (final bad in ['../x.jpg', 'photos/x.gif', 'x.jpg', '']) {
      await expectLater(
        repo.create(CoffeeDraft(name: 'A', photoPath: bad)),
        throwsArgumentError,
        reason: bad,
      );
    }
    expect(await db.select(db.coffees).get(), isEmpty);
  });

  test(
    'update replaces the photo and deletes the old file after commit',
    () async {
      final first = newPhoto();
      final id = await repo.create(CoffeeDraft(name: 'A', photoPath: first));
      final second = newPhoto();
      await repo.update(id, CoffeeDraft(name: 'A', photoPath: second));
      expect(await photoOf(id), second);
      expect(store.fileOf(first).existsSync(), isFalse);
      expect(store.fileOf(second).existsSync(), isTrue);
      expect(store.isPinned(second), isFalse);
    },
  );

  test('update keeps an unchanged photo', () async {
    final path = newPhoto();
    final id = await repo.create(CoffeeDraft(name: 'A', photoPath: path));
    await repo.update(id, CoffeeDraft(name: 'B', photoPath: path));
    expect(store.fileOf(path).existsSync(), isTrue);
  });

  test('removing the photo deletes the file', () async {
    final path = newPhoto();
    final id = await repo.create(CoffeeDraft(name: 'A', photoPath: path));
    await repo.update(id, const CoffeeDraft(name: 'A'));
    expect(await photoOf(id), isNull);
    expect(store.fileOf(path).existsSync(), isFalse);
  });

  test('an old photo another coffee uses is kept', () async {
    final path = newPhoto();
    await repo.create(CoffeeDraft(name: 'A', photoPath: path));
    final b = await repo.create(CoffeeDraft(name: 'B', photoPath: path));
    await repo.update(b, const CoffeeDraft(name: 'B'));
    expect(store.fileOf(path).existsSync(), isTrue);
  });

  test('a failing update deletes nothing', () async {
    final first = newPhoto();
    final id = await repo.create(CoffeeDraft(name: 'A', photoPath: first));
    final second = newPhoto();
    await expectLater(
      repo.update(id, CoffeeDraft(name: ' ', photoPath: second)),
      throwsA(anything),
    );
    expect(await photoOf(id), first);
    expect(store.fileOf(first).existsSync(), isTrue);
    expect(store.fileOf(second).existsSync(), isTrue);
    expect(store.isPinned(second), isTrue);
  });

  test('delete removes the photo file after the commit', () async {
    final path = newPhoto();
    final id = await repo.create(CoffeeDraft(name: 'A', photoPath: path));
    await repo.delete(id);
    expect(store.fileOf(path).existsSync(), isFalse);
  });

  test('a blocked delete keeps the photo', () async {
    final path = newPhoto();
    final fx = Fixtures(db);
    final id = await repo.create(CoffeeDraft(name: 'A', photoPath: path));
    final lot = await fx.lot(id);
    await fx.brew(lot, 15);
    await expectLater(repo.delete(id), throwsA(anything));
    expect(store.fileOf(path).existsSync(), isTrue);
  });

  test('without a janitor nothing is deleted', () async {
    final plain = CoffeesRepository(db);
    final first = newPhoto();
    final id = await plain.create(CoffeeDraft(name: 'A', photoPath: first));
    await plain.update(id, const CoffeeDraft(name: 'A'));
    expect(store.fileOf(first).existsSync(), isTrue);
  });
}
