import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/backup/backup_providers.dart';
import '../../../core/backup/backup_state.dart';
import '../../../core/backup/drive_backup.dart';
import '../../../core/export/import_reader.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/file_transfer.dart';
import '../../../core/ui/action_tile.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/import_error_dialog.dart';
import '../../../core/ui/progress_dialog.dart';
import '../../../core/ui/snack.dart';
import 'backup_guard.dart';
import 'backup_location_section.dart';
import 'backup_status.dart';
import 'data_actions.dart';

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
  await withRestoreDir(ref, (dir) async {
    if (!context.mounted) return;
    final ImportPlan plan;
    try {
      plan = await readFoundBackup(context, ref, picked.value, dir);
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
    await applyRestoredPlan(context, ref, plan);
  });
}
