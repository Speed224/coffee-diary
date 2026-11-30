import 'dart:io';

import 'package:coffee_diary/core/backup/backup_providers.dart';
import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/database_provider.dart';
import 'package:coffee_diary/core/export/export_providers.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:coffee_diary/core/photos/photo_providers.dart';
import 'package:coffee_diary/core/photos/photo_store.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/platform/reminder_scheduler.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_providers.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_file_transfer.dart';
import '../../helpers/fake_reminder_scheduler.dart';
import '../../helpers/temp_dir.dart';
import '../../helpers/test_db.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late ProviderContainer container;
  late FakeFileTransfer files;
  late MemoryBackupStateStore store;
  late Directory root;

  setUp(() {
    files = FakeFileTransfer();
    store = MemoryBackupStateStore(
      const BackupState(
        location: BackupLocation(ref: 'r', label: 'l'),
        auto: true,
      ),
    );
    root = createTestDir();
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(createTestDb()),
        initialSettingsProvider.overrideWithValue(const AppSettings()),
        fileTransferProvider.overrideWithValue(files),
        reminderSchedulerProvider.overrideWithValue(FakeReminderScheduler()),
        backupStateStoreProvider.overrideWithValue(store),
        photoStoreProvider.overrideWithValue(PhotoStore(root)),
        capturesDirProvider.overrideWithValue(
          Directory('${root.path}/captures'),
        ),
        tempDirProvider.overrideWithValue(() async => root),
        supportDirProvider.overrideWithValue(() async => root),
      ],
    );
    addTearDown(container.dispose);
  });

  test('a replace import publishes the file settings and sets undo', () async {
    final transfer = container.read(dataTransferProvider);
    final settings = container.read(settingsProvider.notifier);
    await settings.change((s) => s.copyWith(handedness: Handedness.left));
    final zip = await transfer.buildBackup(dir: Directory('${root.path}/b'));
    await settings.change((s) => s.copyWith(handedness: Handedness.right));

    expect(await container.read(importSnapshotDateProvider.future), isNull);
    final plan = await transfer.readImport(zip);
    await transfer.applyImport(plan, ImportMode.replace);

    expect(container.read(settingsProvider).handedness, Handedness.left);
    container.invalidate(importSnapshotDateProvider);
    expect(await container.read(importSnapshotDateProvider.future), isNotNull);
  });

  test('backup: seeding is no change, an edit makes it pending', () async {
    final service = container.read(backupServiceProvider);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(service.state.location!.ref, 'r');
    expect(service.state.pending, isFalse);

    await CatalogRepository(container.read(appDatabaseProvider))
        .createCustom(CatalogKind.origin, 'Somewhere');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(service.state.pending, isTrue);
    expect(store.state.pending, isTrue);

    final state = await service.backUpNow();
    expect(state.pending, isFalse);
    expect(files.writes.single.ref, 'r');
    expect(files.writtenBytes.single, greaterThan(0));
    expect(
      File('${root.path}/backup/coffee-diary-backup.zip').existsSync(),
      isTrue,
    );
  });
}
