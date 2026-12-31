import 'dart:io';

import 'package:coffee_diary/core/backup/backup_service.dart';
import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/data/local_reset.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/data_transfer.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/recovery/set_aside.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/everything.dart';
import '../../helpers/fake_file_transfer.dart';
import '../../helpers/fake_timers.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/photo_files.dart';
import '../../helpers/temp_dir.dart';
import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

const _loc = BackupLocation(ref: 'content://tree/x', label: 'Coffee Diary');
final _lastBackup = DateTime.utc(2026, 3, 1, 9);

void main() {
  late AppDatabase db;
  late TestTransfer tt;
  late MemoryBackupStateStore store;
  late FakeFileTransfer files;
  late FakeTimers timers;
  late BackupService backup;
  late int builds;

  BackupService makeBackup() => BackupService(
    store: store,
    files: files,
    buildBackup: () async {
      builds++;
      return File('${createTestDir().path}/${BackupService.fileName}')
        ..writeAsStringSync('zip$builds');
    },
    changes: db.tableUpdates().map((_) {}),
    startTimer: timers.startTimer,
  );

  setUp(() async {
    db = createTestDb();
    tt = TestTransfer(db);
    store = MemoryBackupStateStore(
      BackupState(location: _loc, auto: true, lastSuccessAt: _lastBackup),
    );
    files = FakeFileTransfer();
    timers = FakeTimers();
    builds = 0;
    backup = makeBackup();
    await backup.start();
  });
  tearDown(() => backup.dispose());

  LocalReset reset() => LocalReset(backup: backup, transfer: tt.transfer);

  /// A database full of user data, settings and photo files.
  Future<void> fill() async {
    await Fixtures(db).everything();
    await SettingsRepository(db).save(nonDefaultSettings);
    writePhoto(tt.photos, 'photos/a.jpg');
    await db
        .update(db.coffees)
        .write(const CoffeesCompanion(photoPath: Value('photos/a.jpg')));
    Directory('${tt.temp.path}/${DataTransfer.backupBuildDir}').createSync();
    await tt.transfer.applyImport(
      await tt.transfer.readImport(
        await tt.transfer.buildBackup(dir: createTestDir()),
      ),
      ImportMode.merge,
    );
    expect(await tt.transfer.snapshotDate(), isNotNull);
    File('${tt.support.path}/$setAsideFolder/1/coffee_diary.sqlite')
        .createSync(recursive: true);
    expect(await listSetAside(tt.support), hasLength(1));
    await pumpEventQueue();
  }

  test(
    'leaves the state of a fresh install and keeps the backup config',
    () async {
      await fill();
      await reset().run();
      expect(await listSetAside(tt.support), isEmpty);

      final fresh = createTestDb();
      expect(await exportText(db), await exportText(fresh));
      expect(await db.select(db.coffees).get(), isEmpty);
      // A fresh install (ADR-0043): no waters, the default source only.
      expect(await db.select(db.waters).get(), isEmpty);
      expect((await db.select(db.syncSources).get()).map((s) => s.id), [
        defaultSourceId,
      ]);
      expect(await db.select(db.syncRecords).get(), isEmpty);
      expect(await db.select(db.settingsTable).get(), isEmpty);
      expect(tt.published.last, const AppSettings());
      expect(tt.cancelled, 1);
      expect(tt.photos.dir.existsSync(), isFalse);
      expect(
        Directory('${tt.temp.path}/${DataTransfer.backupBuildDir}')
            .existsSync(),
        isFalse,
      );
      expect(await tt.transfer.snapshotDate(), isNull);
      expect(store.state.location!.ref, _loc.ref);
      expect(store.state.auto, isTrue);
      expect(store.state.lastSuccessAt, _lastBackup);
      expect(store.state.paused, isTrue);
    },
  );

  test('after a reset no automatic trigger writes until Resume', () async {
    await fill();
    timers.clear();
    await reset().run();
    await Fixtures(db).coffee(name: 'New');
    await pumpEventQueue();
    expect(backup.state.pending, isTrue);
    timers.advance(BackupService.debounce * 2);
    backup.appHidden();
    await pumpEventQueue();
    expect(builds, 0);
    expect(files.writes, isEmpty);

    // Next start.
    backup.dispose();
    backup = makeBackup();
    await backup.start();
    backup.appHidden();
    timers.advance(BackupService.debounce * 2);
    await pumpEventQueue();
    expect(files.writes, isEmpty);

    await backup.resume();
    timers.advance(BackupService.debounce);
    await pumpEventQueue();
    expect(files.writes, [_loc]);
    expect(store.state.paused, isFalse);
  });

  test('no import resumes automatic backup, merge or replace', () async {
    await fill();
    final file = await tt.transfer.buildBackup(dir: createTestDir());
    await reset().run();
    timers.clear();
    for (final mode in [ImportMode.merge, ImportMode.replace]) {
      await tt.transfer.applyImport(await tt.transfer.readImport(file), mode);
      expect(backup.state.paused, isTrue);
    }
    expect(await db.select(db.coffees).get(), isNotEmpty);
    // The demo-import scenario: the kept backup file is never overwritten.
    timers.advance(BackupService.debounce * 2);
    backup.appHidden();
    await pumpEventQueue();
    expect(files.writes, isEmpty);
    expect(store.state.paused, isTrue);
  });

  test(
    'undoing an import made while paused leaves the backup paused',
    () async {
      await fill();
      final file = await tt.transfer.buildBackup(dir: createTestDir());
      await reset().run();
      await tt.transfer.applyImport(
        await tt.transfer.readImport(file),
        ImportMode.replace,
      );
      timers.clear();
      await tt.transfer.undoLastImport();
      expect(await db.select(db.coffees).get(), isEmpty);
      timers.advance(BackupService.debounce * 2);
      backup.appHidden();
      await pumpEventQueue();
      expect(backup.state.paused, isTrue);
      expect(files.writes, isEmpty);
    },
  );

  test('a failure half-way leaves the data untouched', () async {
    await fill();
    final before = await exportText(db, settings: await tt.stored());
    // Fails while seeding, after every row was deleted.
    await db.customStatement(
      'CREATE TRIGGER boom BEFORE INSERT ON brew_methods '
      "BEGIN SELECT RAISE(ABORT, 'boom'); END",
    );
    await expectLater(reset().run(), throwsA(isA<Exception>()));
    expect(await exportText(db, settings: await tt.stored()), before);
    expect(tt.photos.fileOf('photos/a.jpg').existsSync(), isTrue);
    expect(tt.published, isEmpty);
    // The backup stays paused: the user decides what happens next.
    expect(store.state.paused, isTrue);
  });

  test('when the pause cannot be saved nothing is deleted', () async {
    await fill();
    store = _FailingStore(store.state);
    backup.dispose();
    backup = makeBackup();
    await backup.start();
    await expectLater(reset().run(), throwsA(isA<FileSystemException>()));
    expect(await db.select(db.coffees).get(), isNotEmpty);
    expect(tt.cancelled, 0);
  });
}

class _FailingStore extends MemoryBackupStateStore {
  _FailingStore(super.state);

  @override
  Future<void> save(BackupState state) async =>
      throw const FileSystemException('read-only');
}
