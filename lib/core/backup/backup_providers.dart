import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database_provider.dart';
import '../export/data_transfer.dart';
import '../export/export_providers.dart';
import '../platform/file_transfer.dart';
import '../platform/google_auth.dart';
import 'backup_service.dart';
import 'backup_state.dart';
import 'drive_backup.dart';

/// Where the backup state is kept; tests override it with the memory store.
final backupStateStoreProvider = Provider<BackupStateStore>(
  (ref) => FileBackupStateStore(ref.watch(supportDirProvider)),
);

/// The Google Drive client; widget tests override it with a fake.
final driveBackupProvider = Provider<DriveBackup>(
  (ref) => DriveBackup(auth: ref.watch(googleAuthProvider)),
);

/// The automatic backup; starts watching the database when first read.
final backupServiceProvider = Provider<BackupService>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final transfer = ref.watch(dataTransferProvider);
  final tempDir = ref.watch(tempDirProvider);
  final service = BackupService(
    store: ref.watch(backupStateStoreProvider),
    files: ref.watch(fileTransferProvider),
    drive: ref.watch(driveBackupProvider),
    buildBackup: () async => transfer.buildBackup(
      dir: Directory(
        '${(await tempDir()).path}/${DataTransfer.backupBuildDir}',
      ),
      fileName: BackupService.fileName,
    ),
    // After the database is open, so seeding the built-ins is not a change.
    changes: () async* {
      await db.doWhenOpened((_) async {});
      yield* db.tableUpdates().map((_) {});
    }(),
  );
  ref.onDispose(service.dispose);
  unawaited(service.start());
  return service;
});

/// Where this device can keep the backup (Drive needs Play services).
final backupTargetsProvider = FutureProvider<Set<BackupTarget>>(
  (ref) => ref.watch(backupServiceProvider).targets(),
);

/// The backup state, live.
final backupStateProvider = StreamProvider<BackupState>(
  (ref) => ref.watch(backupServiceProvider).states,
);
