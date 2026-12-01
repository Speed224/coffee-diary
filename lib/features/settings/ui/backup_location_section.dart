import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/backup/backup_providers.dart';
import '../../../core/backup/backup_state.dart';
import '../../../core/backup/drive_backup.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/file_transfer.dart';
import '../../../core/platform/google_auth.dart';
import '../../../core/ui/action_tile.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/progress_dialog.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/setting_tile.dart';
import '../../../core/ui/snack.dart';
import 'backup_status.dart';

/// The backup rows: location, then (once set) auto, back up now and forget.
List<Widget> backupSection(
  BuildContext context,
  WidgetRef ref,
  BackupState state,
  String locale,
) {
  final l10n = context.l10n;
  final location = state.location;
  return [
    SectionHeader(l10n.dataSectionBackup),
    ActionTile(
      icon: Icons.folder_outlined,
      title: l10n.backupLocation,
      subtitle:
          location?.label ??
          (defaultTargetPlatform == TargetPlatform.iOS
              ? l10n.backupLocationHintIos
              : l10n.backupLocationNone),
      onTap: () => chooseLocation(context, ref),
    ),
    if (location != null) ...[
      SettingTile<bool>(
        title: l10n.backupAuto,
        subtitle: l10n.backupAutoHint,
        icon: Icons.sync,
        value: state.auto,
        onChanged: (on) =>
            guarded(context, () => ref.read(backupServiceProvider).setAuto(on)),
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
  ];
}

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

Future<void> chooseLocation(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final service = ref.read(backupServiceProvider);
  final before = service.state;
  try {
    final targets = await ref.read(backupTargetsProvider.future);
    if (!context.mounted) return;
    // One target (iOS, or Android without Drive): the picker opens directly.
    BackupTarget? target = targets.length == 1 ? targets.single : null;
    target ??= (await showPickSheet<BackupTarget>(
      context: context,
      title: l10n.backupLocationChoose,
      options: [
        for (final t in BackupTarget.values)
          if (targets.contains(t)) t,
      ],
      labelOf: (t) => switch (t) {
        BackupTarget.drive => l10n.backupTargetDrive,
        BackupTarget.folder => l10n.backupTargetFolder,
      },
      iconOf: (t) => switch (t) {
        BackupTarget.drive => Icons.add_to_drive,
        BackupTarget.folder => Icons.folder_outlined,
      },
      subtitleOf: (t) => switch (t) {
        BackupTarget.drive => l10n.backupTargetDriveHint,
        BackupTarget.folder => l10n.backupTargetFolderHint,
      },
    ))?.value;
    if (target == null || !context.mounted) return;
    final chosen = target;
    final after = await runWithProgress(
      context,
      message: l10n.backupRunning,
      task: () => service.chooseLocation(chosen),
    );
    final changed =
        after.location?.ref != before.location?.ref ||
        after.lastAttemptAt != before.lastAttemptAt;
    if (changed && after.lastError == null && context.mounted) {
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

Future<void> backUpNow(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final service = ref.read(backupServiceProvider);
  try {
    final after = await runWithProgress(
      context,
      message: l10n.backupRunning,
      task: service.backUpNow,
    );
    if (!context.mounted) return;
    if (after.lastError == null) snack(context, l10n.backupDone);
    if (after.lastError == BackupError.offline) {
      snack(context, l10n.backupDriveOffline);
    }
  } on Exception {
    // The service records its own failures; this is a picker or busy error.
    if (context.mounted) snack(context, l10n.commonSaveError);
  }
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
