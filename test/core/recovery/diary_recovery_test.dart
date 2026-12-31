import 'dart:io';

import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/import_exception.dart';
import 'package:coffee_diary/core/export/zip.dart';
import 'package:coffee_diary/core/recovery/diary_recovery.dart';
import 'package:coffee_diary/core/recovery/set_aside.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/temp_dir.dart';
import '../../helpers/transfer.dart';

class _FailingStore extends MemoryBackupStateStore {
  @override
  Future<void> save(BackupState state) => throw const FileSystemException();
}

void main() {
  late Directory docs;
  late Directory support;
  late File dbFile;
  late File photo;
  late MemoryBackupStateStore backup;

  AppDatabase openFile() =>
      AppDatabase(NativeDatabase.createBackgroundConnection(dbFile));

  DiaryRecovery rig({AppDatabase Function()? open, BackupStateStore? store}) =>
      DiaryRecovery(
        documents: docs,
        support: support,
        open: open ?? openFile,
        backupState: store ?? backup,
        now: () => exportClock,
      );

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    final root = createTestDir();
    docs = Directory('${root.path}/docs')..createSync();
    support = Directory('${root.path}/support')..createSync();
    dbFile = File('${docs.path}/coffee_diary.sqlite');
    photo = File('${docs.path}/photos/p1.jpg')..createSync(recursive: true);
    backup = MemoryBackupStateStore();
  });

  /// A diary that does not open, with a journal and a photo.
  void breakDiary() {
    dbFile.writeAsStringSync('not a database ' * 100);
    File('${dbFile.path}-wal').writeAsStringSync('wal');
    photo.writeAsStringSync('photo');
  }

  void expectUntouched() {
    expect(dbFile.readAsStringSync(), startsWith('not a database'));
    expect(File('${dbFile.path}-wal').readAsStringSync(), 'wal');
    expect(photo.readAsStringSync(), 'photo');
    final aside = Directory('${support.path}/$setAsideFolder');
    expect(aside.existsSync() ? aside.listSync() : const <Object>[], isEmpty);
  }

  /// A backup ZIP of a diary whose settings differ from the defaults.
  Future<File> backupFile() async {
    final source = AppDatabase.inMemory();
    addTearDown(source.close);
    final t = TestTransfer(source)..settings = nonDefaultSettings;
    return t.transfer.buildBackupExport();
  }

  test('a broken diary fails to open and is left as it is', () async {
    breakDiary();
    await expectLater(rig().open(), throwsA(anything));
    // SQLite itself drops a journal that does not belong to the file.
    File('${dbFile.path}-wal').writeAsStringSync('wal');
    expectUntouched();
  });

  test('start over opens an empty diary and sets the old one aside', () async {
    breakDiary();
    final opened = await rig().startOver();
    expect(await opened.db.select(opened.db.coffees).get(), isEmpty);
    expect(photo.existsSync(), isFalse);
    expect(backup.state.paused, isTrue);
    await opened.db.close();

    final aside = (await listSetAside(support)).single;
    expect(aside.at.isAtSameMomentAs(exportClock), isTrue);
    final zip = await packDiary(aside.dir, File('${support.path}/copy.zip'));
    final reader = await ZipReader.open(zip);
    expect(
      {for (final e in reader.entries) e.name},
      {'coffee_diary.sqlite', 'coffee_diary.sqlite-wal', 'photos/p1.jpg'},
    );
    await reader.close();

    // The next launch opens the new diary and keeps the old one aside.
    final again = await rig().open();
    await again.db.close();
    expect(await listSetAside(support), hasLength(1));
  });

  test('restore opens the backup with its settings', () async {
    breakDiary();
    final opened = await rig().restore(await backupFile());
    expect(opened.settings.handedness, nonDefaultSettings.handedness);
    expect(
      (await SettingsRepository(opened.db).load()).locale,
      nonDefaultSettings.locale,
    );
    await opened.db.close();
    expect(await listSetAside(support), hasLength(1));
  });

  test('a file that is not a backup changes nothing', () async {
    breakDiary();
    final file = File('${support.path}/x.zip')..writeAsStringSync('nope');
    await expectLater(rig().restore(file), throwsA(isA<ImportException>()));
    expectUntouched();
  });

  test('a new diary that cannot be created changes nothing', () async {
    breakDiary();
    AppDatabase nowhere() =>
        AppDatabase(NativeDatabase(File('${docs.path}/no/such/dir.sqlite')));
    // A folder in place of the parent: the file cannot be created.
    File('${docs.path}/no').writeAsStringSync('');
    await expectLater(rig(open: nowhere).startOver(), throwsA(anything));
    expectUntouched();
  });

  test('when the backup cannot be paused nothing changes', () async {
    breakDiary();
    await expectLater(
      rig(store: _FailingStore()).startOver(),
      throwsA(isA<FileSystemException>()),
    );
    expectUntouched();
  });

  // Killed after each step of the move, and after the new diary was written.
  for (var moved = 0; moved <= 3; moved++) {
    for (final created in [false, if (moved == 3) true]) {
      test('killed after $moved moves (new diary: $created): the next launch '
          'puts everything back', () async {
        breakDiary();
        final aside = Directory('${support.path}/$setAsideFolder/1')
          ..createSync(recursive: true);
        const had = [
          'coffee_diary.sqlite',
          'coffee_diary.sqlite-wal',
          'photos',
        ];
        File('${aside.path}/$movingMarker')
            .writeAsStringSync('["${had.join('","')}"]');
        for (final name in had.take(moved)) {
          final path = '${docs.path}/$name';
          (FileSystemEntity.isDirectorySync(path)
                  ? Directory(path)
                  : File(path))
              .renameSync('${aside.path}/$name');
        }
        if (created) {
          dbFile.writeAsStringSync('new');
          File('${dbFile.path}-shm').writeAsStringSync('new');
          photo.createSync(recursive: true);
        }
        expect(await listSetAside(support), isEmpty);
        final launch = rig(open: () => throw StateError('broken')).open();
        await expectLater(launch, throwsStateError);
        expectUntouched();
        expect(File('${dbFile.path}-shm').existsSync(), isFalse);
      });
    }
  }

  for (final marker in ['["coffee_diary.sqlite","photos"]', 'garbage']) {
    test('killed during the undo (marker: $marker): a copy or the next launch '
        'finishes it', () async {
      // The database is back; the photos are not, and the new diary's folder
      // is still in the way.
      dbFile.writeAsStringSync('old');
      photo.writeAsStringSync('new');
      final aside = '${support.path}/$setAsideFolder/1';
      File('$aside/photos/p1.jpg')
        ..createSync(recursive: true)
        ..writeAsStringSync('photo');
      File('$aside/$movingMarker').writeAsStringSync(marker);

      await rig().pack(File('${support.path}/copy.zip'));
      expect(dbFile.readAsStringSync(), 'old');
      expect(photo.readAsStringSync(), 'photo');
      expect(Directory(aside).existsSync(), isFalse);
    });
  }

  test('a working diary opens with its settings', () async {
    final db = openFile();
    await SettingsRepository(db)
        .save(const AppSettings(handedness: Handedness.left));
    await db.close();
    final opened = await rig().open();
    expect(opened.settings.handedness, Handedness.left);
    await opened.db.close();
    expect(backup.state.paused, isFalse);
  });
}
