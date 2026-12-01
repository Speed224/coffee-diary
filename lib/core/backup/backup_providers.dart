import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database_provider.dart';
import '../export/export_providers.dart';
import '../platform/file_transfer.dart';
import 'backup_service.dart';
import 'backup_state.dart';

/// Where the backup state is kept; tests override it with the memory store.
final backupStateStoreProvider = Provider<BackupStateStore>(
  (ref) => FileBackupStateStore(ref.watch(supportDirProvider)),
);

/// The automatic backup; starts watching the database when first read.
final backupServiceProvider = Provider<BackupService>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final transfer = ref.watch(dataTransferProvider);
  final tempDir = ref.watch(tempDirProvider);
  final service = BackupService(
    store: ref.watch(backupStateStoreProvider),
    files: ref.watch(fileTransferProvider),
    buildBackup: () async => transfer.buildBackup(
      dir: Directory('${(await tempDir()).path}/backup'),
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

/// Where this device can keep the backup (Drive is Android-only).
final backupTargetsProvider = FutureProvider<Set<BackupTarget>>(
  (ref) => ref.watch(fileTransferProvider).backupTargets(),
);

/// The backup state, live.
final backupStateProvider = StreamProvider<BackupState>(
  (ref) => ref.watch(backupServiceProvider).states,
);
