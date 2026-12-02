import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../backup/backup_providers.dart';
import '../db/database_provider.dart';
import '../photos/photo_providers.dart';
import '../platform/file_transfer.dart';
import '../rating/rating_providers.dart';
import '../settings/settings_providers.dart';
import 'data_transfer.dart';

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

/// Builds exports and applies imports. A replace import cancels the rating
/// reminders first, then publishes the imported settings and resumes a paused
/// automatic backup (ADR-0041; read lazily, the backup service builds on this
/// provider).
final Provider<DataTransfer> dataTransferProvider = Provider<DataTransfer>(
  (ref) => DataTransfer(
    db: ref.watch(appDatabaseProvider),
    janitor: ref.watch(photoJanitorProvider),
    files: ref.watch(fileTransferProvider),
    tempDir: ref.watch(tempDirProvider),
    supportDir: ref.watch(supportDirProvider),
    settings: () => ref.read(settingsProvider),
    cancelReminders: () => ref.read(ratingRemindersProvider).cancelAll(),
    publishSettings: (s) =>
        ref.read(settingsProvider.notifier).change((_) => s),
    afterReplace: () => ref.read(backupServiceProvider).resume(),
  ),
);

/// When the import safety copy was made; null when there is nothing to undo.
/// Invalidate it after an import or an undo.
final importSnapshotDateProvider = FutureProvider<DateTime?>(
  (ref) => ref.watch(dataTransferProvider).snapshotDate(),
);
