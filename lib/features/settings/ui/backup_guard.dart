import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/backup/backup_providers.dart';
import '../../../core/backup/backup_service.dart';
import '../../../core/backup/drive_backup.dart';
import '../../../core/export/export_providers.dart';
import '../../../core/export/import_exception.dart';
import '../../../core/export/import_reader.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/file_transfer.dart';
import '../../../core/ui/progress_dialog.dart';
import '../../../core/ui/snack.dart';
import 'backup_location_section.dart';
import 'data_actions.dart';
import 'drive_restore.dart';
import 'found_backup_sheet.dart';

/// Runs [body] with a fresh temporary folder for copied backups and deletes
/// it afterwards (a plan reads its photos from the file when applied, so
/// [body] must cover the whole import).
Future<T> withRestoreDir<T>(
  WidgetRef ref,
  Future<T> Function(Directory dir) body,
) async {
  final base = await ref.read(tempDirProvider)();
  final dir = Directory('${base.path}/backup-restore');
  if (dir.existsSync()) dir.deleteSync(recursive: true);
  dir.createSync(recursive: true);
  try {
    return await body(dir);
  } finally {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

/// Copies [backup] of the current location (a Drive version or the folder's
/// file) into [dir] and reads it, with progress. Throws [DriveFailure],
/// [ImportException] or the platform's exception.
Future<ImportPlan> readFoundBackup(
  BuildContext context,
  WidgetRef ref,
  FoundBackup backup,
  Directory dir,
) {
  final service = ref.read(backupServiceProvider);
  final transfer = ref.read(dataTransferProvider);
  return runWithProgress(
    context,
    message: context.l10n.importReading,
    task: () async {
      final file = File('${dir.path}/${BackupService.fileName}');
      await service.downloadBackup(backup, file);
      return transfer.readImport(file);
    },
  );
}

/// The guard of R16 for Google Drive and folders: choosing the location
/// found a backup this phone does not write. The backup is already held;
/// shows what that backup holds and lets the user restore it, replace it (on
/// Drive a copy is kept) or cancel (still held).
Future<void> backupGuard(
  BuildContext context,
  WidgetRef ref,
  FoundBackup found,
) async {
  final l10n = context.l10n;
  final texts = foundBackupTexts(
    l10n,
    ref.read(backupServiceProvider).state.location,
  );
  await withRestoreDir(ref, (dir) async {
    if (!context.mounted) return;
    ImportPlan? plan;
    ImportException? problem;
    try {
      plan = await readFoundBackup(context, ref, found, dir);
    } on ImportException catch (e) {
      problem = e;
    } on DriveFailure catch (e) {
      if (context.mounted) {
        snack(context, driveFailureText(l10n, e, l10n.commonLoadError));
      }
      return;
    } on Exception {
      if (context.mounted) snack(context, l10n.commonLoadError);
      return;
    }
    if (!context.mounted) return;
    final choice = await showFoundBackupSheet(
      context,
      texts: texts,
      modified: found.modifiedTime?.toLocal(),
      size: found.size,
      plan: plan,
      problem: problem,
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case FoundBackupChoice.restore:
        await applyRestoredPlan(context, ref, plan!);
      case FoundBackupChoice.replace:
        // The paused branch of backUpNow saves the Drive copy first.
        await backUpNow(context, ref, confirmed: true);
    }
  });
}

/// Imports a plan read from the backup location. An applied import ends the
/// hold (DR6) with no copy kept (the data was just restored from that
/// backup); Undo holds the backup again, so the data from before the restore
/// never overwrites it.
Future<void> applyRestoredPlan(
  BuildContext context,
  WidgetRef ref,
  ImportPlan plan,
) async {
  final l10n = context.l10n;
  final service = ref.read(backupServiceProvider);
  final applied = await importPlan(context, ref, plan, onUndone: service.pause);
  if (!applied || !service.state.paused || !context.mounted) return;
  try {
    await service.resume(keepPrevious: false);
  } on DriveFailure catch (e) {
    if (context.mounted) {
      snack(context, driveFailureText(l10n, e, l10n.commonSaveError));
    }
  } on Exception {
    if (context.mounted) snack(context, l10n.commonSaveError);
  }
}
