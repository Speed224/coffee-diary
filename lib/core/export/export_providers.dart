import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../db/database_provider.dart';
import '../maintenance/maintenance_providers.dart';
import '../photos/photo_providers.dart';
import '../platform/file_transfer.dart';
import '../rating/rating_providers.dart';
import '../recovery/set_aside.dart';
import '../settings/settings_providers.dart';
import 'data_transfer.dart';
import 'export_files.dart';

/// The temporary directory (exports, imports, backup build); tests override
/// it with a throw-away directory.
final tempDirProvider = Provider<Future<Directory> Function()>(
  (ref) => getTemporaryDirectory,
);

/// The app-support directory (import safety copy, `backup_state.json`); tests
/// override it with a throw-away directory.
final supportDirProvider = Provider<Future<Directory> Function()>(
  (ref) => getApplicationSupportDirectory,
);

/// Prepares and hands over export files.
final exportFilesProvider = Provider<ExportFiles>(
  (ref) =>
      ExportFiles(ref.watch(fileTransferProvider), ref.watch(tempDirProvider)),
);

/// The diaries set aside by the recovery screen; invalidate it after a delete
/// or a reset.
final setAsideProvider = FutureProvider<List<SetAsideDiary>>(
  (ref) async => listSetAside(await ref.watch(supportDirProvider)()),
);

/// Builds exports and applies imports. A replace import cancels the rating
/// and maintenance reminders first and publishes the imported settings afterwards.
final dataTransferProvider = Provider<DataTransfer>(
  (ref) => DataTransfer(
    db: ref.watch(appDatabaseProvider),
    janitor: ref.watch(photoJanitorProvider),
    files: ref.watch(exportFilesProvider),
    tempDir: ref.watch(tempDirProvider),
    supportDir: ref.watch(supportDirProvider),
    settings: () => ref.read(settingsProvider),
    cancelReminders: () async {
      await ref.read(ratingRemindersProvider).cancelAll();
      await ref.read(maintenanceRemindersProvider).cancelAll();
    },
    publishSettings: (s) =>
        ref.read(settingsProvider.notifier).change((_) => s),
  ),
);

/// When the import safety copy was made; null when there is nothing to undo.
/// Invalidate it after an import or an undo.
final importSnapshotDateProvider = FutureProvider<DateTime?>(
  (ref) => ref.watch(dataTransferProvider).snapshotDate(),
);
