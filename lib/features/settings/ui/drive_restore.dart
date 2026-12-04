import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/backup/backup_providers.dart';
import '../../../core/backup/backup_service.dart';
import '../../../core/backup/backup_state.dart';
import '../../../core/backup/drive_backup.dart';
import '../../../core/export/export_providers.dart';
import '../../../core/export/import_exception.dart';
import '../../../core/export/import_reader.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/file_transfer.dart';
import '../../../core/ui/action_tile.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/progress_dialog.dart';
import '../../../core/ui/snack.dart';
import 'backup_location_section.dart';
import 'backup_status.dart';
import 'data_actions.dart';
import 'drive_found_sheet.dart';

/// The rows of "Restore": import a file and, when Google Drive is offered or
/// is the backup location, restore from Drive. One list for the Backup &
/// export page and for Settings while the backup is paused.
List<Widget> restoreTiles(
  BuildContext context,
  WidgetRef ref,
  BackupState state,
) {
  final offered = ref.watch(backupTargetsProvider).value;
  final drive =
      DriveBackup.owns(state.location) ||
      (offered?.contains(BackupTarget.drive) ?? false);
  return [
    importBackupTile(context, ref),
    if (drive) driveRestoreTile(context, ref, state),
  ];
}

/// "Restore from Google Drive". Before Drive is connected it runs the connect
/// flow, which then shows the guard (R16, DR13).
Widget driveRestoreTile(
  BuildContext context,
  WidgetRef ref,
  BackupState state,
) {
  final l10n = context.l10n;
  final connected = DriveBackup.owns(state.location);
  return ActionTile(
    icon: Icons.restore,
    title: l10n.driveRestore,
    subtitle: connected ? l10n.driveRestoreHint : l10n.driveRestoreConnectHint,
    onTap: () => connected
        ? restoreFromDrive(context, ref)
        : chooseLocation(context, ref, BackupTarget.drive),
  );
}

/// What a Drive read or copy failure says; [fallback] for the generic ones.
String driveFailureText(
  AppLocalizations l10n,
  DriveFailure failure,
  String fallback,
) => switch (failure.status) {
  BackupWriteStatus.offline => l10n.backupDriveOffline,
  BackupWriteStatus.unavailable => l10n.backupErrorDriveAccess,
  BackupWriteStatus.storageFull => l10n.backupErrorStorageFull,
  _ => fallback,
};

/// Runs [body] with a fresh temporary folder for downloaded backups and
/// deletes it afterwards (a plan reads its photos from the file when applied,
/// so [body] must cover the whole import).
Future<T> withDriveRestoreDir<T>(
  WidgetRef ref,
  Future<T> Function(Directory dir) body,
) async {
  final base = await ref.read(tempDirProvider)();
  final dir = Directory('${base.path}/drive-restore');
  if (dir.existsSync()) dir.deleteSync(recursive: true);
  dir.createSync(recursive: true);
  try {
    return await body(dir);
  } finally {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

/// Downloads [version] into [dir] and reads it, with progress. Throws
/// [DriveFailure] or [ImportException].
Future<ImportPlan> readDriveBackup(
  BuildContext context,
  WidgetRef ref,
  DriveBackupVersion version,
  Directory dir,
) {
  final service = ref.read(backupServiceProvider);
  final transfer = ref.read(dataTransferProvider);
  return runWithProgress(
    context,
    message: context.l10n.importReading,
    task: () async {
      final file = File('${dir.path}/${BackupService.fileName}');
      await service.downloadDrive(version, file);
      return transfer.readImport(file);
    },
  );
}

/// Lists the backups on Google Drive (latest, older versions, the copy kept
/// before a replace), downloads the picked one and opens the usual import
/// preview. An applied import ends a hold (DR6).
Future<void> restoreFromDrive(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final locale = Localizations.localeOf(context).toLanguageTag();
  final service = ref.read(backupServiceProvider);
  final List<DriveBackupVersion> versions;
  try {
    versions = await runWithProgress(
      context,
      message: l10n.importReading,
      task: service.driveVersions,
    );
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
  if (versions.isEmpty) {
    snack(context, l10n.driveVersionsEmpty);
    return;
  }
  final picked = await showPickSheet<DriveBackupVersion>(
    context: context,
    title: l10n.driveVersionsTitle,
    options: versions,
    labelOf: (v) =>
        DateFormat.yMMMd(locale).add_Hm().format(v.modifiedTime.toLocal()),
    subtitleOf: (v) => [
      if (v.size != null) formatBytes(l10n, locale, v.size!),
      switch (v.kind) {
        DriveVersionKind.current => l10n.driveVersionLatest,
        DriveVersionKind.previous => l10n.driveVersionPrevious,
        DriveVersionKind.revision => null,
      },
    ].nonNulls.join(' · '),
  );
  if (picked == null || !context.mounted) return;
  await withDriveRestoreDir(ref, (dir) async {
    if (!context.mounted) return;
    final ImportPlan plan;
    try {
      plan = await readDriveBackup(context, ref, picked.value, dir);
    } on DriveFailure catch (e) {
      if (context.mounted) {
        snack(context, driveFailureText(l10n, e, l10n.commonLoadError));
      }
      return;
    } on Exception catch (e) {
      if (context.mounted) await showImportProblem(context, e);
      return;
    }
    if (!context.mounted) return;
    await _applyDrivePlan(context, ref, plan);
  });
}

/// The guard of R16: connecting Drive found a backup this phone does not
/// write. The backup is already held; shows what the Drive file holds and
/// lets the user restore it, replace it (a copy is kept) or cancel (still
/// held).
Future<void> driveGuard(
  BuildContext context,
  WidgetRef ref,
  DriveBackupVersion found,
) async {
  final l10n = context.l10n;
  await withDriveRestoreDir(ref, (dir) async {
    if (!context.mounted) return;
    ImportPlan? plan;
    ImportException? problem;
    try {
      plan = await readDriveBackup(context, ref, found, dir);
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
    final choice = await showDriveFoundSheet(
      context,
      modified: found.modifiedTime.toLocal(),
      size: found.size,
      plan: plan,
      problem: problem,
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case DriveFoundChoice.restore:
        await _applyDrivePlan(context, ref, plan!);
      case DriveFoundChoice.replace:
        // The paused branch of backUpNow saves the copy first.
        await backUpNow(context, ref, confirmed: true);
    }
  });
}

/// Imports a plan read from Drive. An applied import ends the hold (DR6) with
/// no copy kept (the data was just restored from that backup); Undo holds the
/// backup again, so the data from before the restore never overwrites Drive.
Future<void> _applyDrivePlan(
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
