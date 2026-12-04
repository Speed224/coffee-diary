import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/backup/backup_providers.dart';
import '../../../core/backup/backup_service.dart';
import '../../../core/backup/backup_state.dart';
import '../../../core/backup/drive_backup.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/file_transfer.dart';
import '../../../core/platform/google_auth.dart';
import '../../../core/ui/action_tile.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/progress_dialog.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/setting_tile.dart';
import '../../../core/ui/snack.dart';
import 'backup_guard.dart';
import 'backup_status.dart';
import 'drive_restore.dart';

/// The automatic-backup rows: one explicit row per destination this device
/// offers ("Cloud backup" = Google Drive, "Backup to a folder"). Only one is
/// active; under it come the switch, "Back up now" and "Disconnect" / "Stop
/// using this folder". While paused (ADR-0041) "Resume automatic backup"
/// comes first.
List<Widget> backupSection(
  BuildContext context,
  WidgetRef ref,
  BackupState state,
  String locale,
) {
  final l10n = context.l10n;
  final location = state.location;
  final active = location == null ? null : _targetOf(location);
  // Until the offered destinations are known only the header shows, so the
  // rows do not jump when Drive turns out to be available.
  final offered = ref.watch(backupTargetsProvider).value;
  if (offered == null) return [SectionHeader(l10n.dataSectionBackup)];
  return [
    SectionHeader(l10n.dataSectionBackup),
    if (state.paused) resumeTile(context, ref),
    for (final target in BackupTarget.values)
      if (offered.contains(target) || target == active) ...[
        ActionTile(
          icon: switch (target) {
            BackupTarget.drive => Icons.add_to_drive,
            BackupTarget.folder => Icons.folder_outlined,
          },
          title: switch (target) {
            BackupTarget.drive => l10n.backupCloud,
            BackupTarget.folder => l10n.backupFolder,
          },
          subtitle: target == active
              ? location!.label
              : switch (target) {
                  BackupTarget.drive => l10n.backupCloudConnect,
                  BackupTarget.folder =>
                    defaultTargetPlatform == TargetPlatform.iOS
                        ? l10n.backupLocationHintIos
                        : l10n.backupTargetFolderHint,
                },
          onTap: () => chooseLocation(context, ref, target),
        ),
        if (target == active) ...[
          SettingTile<bool>(
            title: l10n.backupAuto,
            subtitle: l10n.backupAutoHintShort,
            help: l10n.backupAutoHint,
            icon: Icons.sync,
            value: state.auto,
            onChanged: (on) => guarded(
              context,
              () => ref.read(backupServiceProvider).setAuto(on),
            ),
          ),
          ActionTile(
            icon: Icons.backup_outlined,
            title: l10n.backupNow,
            subtitle: backupStatusText(l10n, state, locale, showOff: false),
            error: state.failing,
            onTap: state.running ? null : () => backUpNow(context, ref),
          ),
          ActionTile(
            icon: Icons.link_off,
            title: forgetTexts(l10n, location).title,
            onTap: () => forget(context, ref),
          ),
        ],
      ],
  ];
}

/// The kind of destination [at] is.
BackupTarget _targetOf(BackupLocation at) =>
    DriveBackup.owns(at) ? BackupTarget.drive : BackupTarget.folder;

/// Runs [action]; a failure shows [message] (default: the export failure).
Future<void> guarded(
  BuildContext context,
  Future<void> Function() action, {
  String? message,
}) async {
  final text = message ?? context.l10n.exportFailed;
  try {
    await action();
  } on Exception {
    if (context.mounted) snack(context, text);
  }
}

/// Sets [target] up as the backup destination (again, when it already is:
/// another account or folder). Switching from the other destination asks
/// first.
Future<void> chooseLocation(
  BuildContext context,
  WidgetRef ref,
  BackupTarget target,
) async {
  final l10n = context.l10n;
  final service = ref.read(backupServiceProvider);
  final before = service.state;
  final current = before.location;
  try {
    if (current != null && _targetOf(current) != target) {
      final toDrive = target == BackupTarget.drive;
      final ok = await showConfirmDialog(
        context: context,
        title: toDrive ? l10n.backupSwitchToDrive : l10n.backupSwitchToFolder,
        message: toDrive
            ? l10n.backupSwitchMessage
            : l10n.backupSwitchFromDriveMessage,
        confirmLabel: l10n.backupSwitch,
      );
      if (!ok) return;
    }
    if (!context.mounted) return;
    final result = await runWithProgress(
      context,
      message: l10n.backupRunning,
      task: () => service.chooseLocation(target),
    );
    final existing = result.existing;
    if (existing != null) {
      // Another backup is there (Drive or folder): nothing was written and
      // the backup is held until the user chooses (R16).
      if (context.mounted) await backupGuard(context, ref, existing);
      return;
    }
    final after = result.state;
    final changed =
        after.location?.ref != before.location?.ref ||
        after.lastAttemptAt != before.lastAttemptAt;
    // Paused: the location is kept but nothing was written (ADR-0041).
    if (changed &&
        after.lastError == null &&
        !after.paused &&
        context.mounted) {
      snack(context, l10n.backupDone);
    }
  } on BackupLocationRejected {
    if (context.mounted) snack(context, l10n.backupLocationRejected);
  } on GoogleAuthException catch (e) {
    if (!context.mounted) return;
    snack(context, switch (e.failure) {
      GoogleAuthFailure.offline => l10n.backupDriveOffline,
      GoogleAuthFailure.notSetUp => l10n.backupDriveNotSetUp,
      GoogleAuthFailure.unavailable => l10n.backupDriveUnavailable,
      GoogleAuthFailure.needsUser ||
      GoogleAuthFailure.failed => l10n.commonSaveError,
    });
  } on Exception {
    if (context.mounted) snack(context, l10n.commonSaveError);
  }
}

/// Writes the backup now, with progress and the result in a SnackBar; while
/// paused it first asks, since it replaces the kept backup (ADR-0041).
/// On Drive the backup there is first saved as a copy (ADR-0053). [confirmed]
/// skips the question when the caller already asked (the guard's Replace).
/// Returns true when the backup was written.
Future<bool> backUpNow(
  BuildContext context,
  WidgetRef ref, {
  bool confirmed = false,
}) async {
  final l10n = context.l10n;
  final service = ref.read(backupServiceProvider);
  if (service.state.paused) {
    if (!confirmed) {
      final ok = await showConfirmDialog(
        context: context,
        title: l10n.backupNowPausedTitle,
        message: overwriteMessage(l10n, service.state.location),
        confirmLabel: l10n.backupNow,
      );
      if (!ok || !context.mounted) return false;
    }
    if (!await _endHold(context, service)) return false;
    if (!context.mounted) return false;
  }
  try {
    final after = await runWithProgress(
      context,
      message: l10n.backupRunning,
      task: service.backUpNow,
    );
    // A same-named Drive file this phone did not write holds the backup again
    // (`exists`): nothing was written, so no success.
    final written = after.lastError == null && !after.paused;
    if (!context.mounted) return written;
    if (written) snack(context, l10n.backupDone);
    if (after.paused) snack(context, l10n.backupPaused);
    if (after.lastError == BackupError.offline) {
      snack(context, l10n.backupDriveOffline);
    }
    return written;
  } on Exception {
    // The service records its own failures; this is a picker or busy error.
    if (context.mounted) snack(context, l10n.commonSaveError);
    return false;
  }
}

/// What replacing the backup with this phone's data says: on Drive the old
/// one is kept as a copy first.
String overwriteMessage(AppLocalizations l10n, BackupLocation? at) =>
    DriveBackup.owns(at)
    ? l10n.backupOverwriteDriveMessage
    : l10n.backupOverwriteMessage;

/// Lets the backup run again after a confirmed choice (on Drive the copy is
/// saved first). A failure shows its message and leaves the backup held.
Future<bool> _endHold(BuildContext context, BackupService service) async {
  final l10n = context.l10n;
  try {
    await service.resume();
    return true;
  } on DriveFailure catch (e) {
    if (context.mounted) {
      snack(context, driveFailureText(l10n, e, l10n.commonSaveError));
    }
  } on Exception {
    if (context.mounted) snack(context, l10n.commonSaveError);
  }
  return false;
}

/// The "Resume automatic backup" row shown while paused (ADR-0041).
Widget resumeTile(BuildContext context, WidgetRef ref) {
  final l10n = context.l10n;
  return ActionTile(
    icon: Icons.play_circle_outline,
    title: l10n.backupResume,
    subtitle: l10n.backupResumeHint,
    onTap: () => resumeBackup(context, ref),
  );
}

/// Asks, then lets automatic backup run again: the next backup replaces the
/// backup file with the data on the phone.
Future<void> resumeBackup(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final service = ref.read(backupServiceProvider);
  final ok = await showConfirmDialog(
    context: context,
    title: l10n.backupResumeConfirmTitle,
    message: overwriteMessage(l10n, service.state.location),
    confirmLabel: l10n.backupResumeConfirm,
  );
  if (!ok || !context.mounted) return;
  await _endHold(context, service);
}

/// Title and message of "stop using this location": Drive says Disconnect.
({String title, String message}) forgetTexts(
  AppLocalizations l10n,
  BackupLocation? at,
) => DriveBackup.owns(at)
    ? (
        title: l10n.backupDisconnectDrive,
        message: l10n.backupDisconnectDriveMessage,
      )
    : (title: l10n.backupForget, message: l10n.backupForgetMessage);

Future<void> forget(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final service = ref.read(backupServiceProvider);
  final texts = forgetTexts(l10n, service.state.location);
  final ok = await showConfirmDialog(
    context: context,
    title: texts.title,
    message: texts.message,
    confirmLabel: texts.title,
  );
  if (!ok || !context.mounted) return;
  await guarded(context, service.forgetLocation, message: l10n.commonSaveError);
}
