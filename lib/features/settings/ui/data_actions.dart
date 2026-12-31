import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/backup/backup_providers.dart';
import '../../../core/export/export_files.dart';
import '../../../core/export/export_names.dart';
import '../../../core/export/export_providers.dart';
import '../../../core/export/import_exception.dart';
import '../../../core/export/import_reader.dart';
import '../../../core/export/importer.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/file_transfer.dart';
import '../../../core/recovery/set_aside.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/ui/action_tile.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/progress_dialog.dart';
import '../../../core/ui/snack.dart';
import 'import_error_dialog.dart';
import 'import_sheet.dart';

/// The strings in the language [settings] will apply; [fallback] when they
/// follow the system or name a language the app doesn't ship (messages built
/// right after an import or a reset changed the settings).
AppLocalizations l10nFor(AppSettings settings, AppLocalizations fallback) {
  final locale = settings.locale;
  if (locale == null ||
      !AppLocalizations.supportedLocales.any(
        (l) => l.languageCode == locale.languageCode,
      )) {
    return fallback;
  }
  return lookupAppLocalizations(locale);
}

/// Exports a backup ZIP or, with [csv], the brews; asks Share or Save first.
/// Returns true once the file was shared or saved.
Future<bool> exportData(
  BuildContext context,
  WidgetRef ref, {
  required bool csv,
}) {
  final l10n = context.l10n;
  final transfer = ref.read(dataTransferProvider);
  return shareOrSave(
    context,
    ref,
    title: csv ? l10n.dataExportCsv : l10n.dataExportBackup,
    mimeType: csv ? 'text/csv' : zipMimeType,
    build: () =>
        csv ? transfer.buildBrewsCsv(l10n) : transfer.buildBackupExport(),
  );
}

/// The type of the ZIP files handed over.
const String zipMimeType = 'application/zip';

/// Asks Share or Save under [title], then hands over the file [build] makes.
/// Returns true once the file was shared or saved.
Future<bool> shareOrSave(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required String mimeType,
  required Future<File> Function() build,
}) async {
  final l10n = context.l10n;
  final files = ref.read(exportFilesProvider);
  final to = await showPickSheet<ExportDestination>(
    context: context,
    title: title,
    options: ExportDestination.values,
    labelOf: (d) => switch (d) {
      ExportDestination.share => l10n.exportShare,
      ExportDestination.saveAs => l10n.exportSaveAs,
    },
    leadingOf: (d) => Icon(switch (d) {
      ExportDestination.share => Icons.share_outlined,
      ExportDestination.saveAs => Icons.save_alt,
    }),
  );
  if (to == null || !context.mounted) return false;
  try {
    final file = await runWithProgress(
      context,
      message: l10n.exportWorking,
      task: build,
    );
    final saved = await files.deliver(file, to.value, mimeType);
    if (saved && to.value == ExportDestination.saveAs && context.mounted) {
      snack(context, l10n.exportSaved);
    }
    return saved;
  } on Exception {
    if (context.mounted) snack(context, l10n.exportFailed);
    return false;
  }
}

/// Shares or saves the diary files in [from] as they are, in one ZIP
/// (ADR-0064): a diary that does not open cannot be exported.
Future<bool> copyDiaryFiles(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required Directory from,
}) => shareOrSave(
  context,
  ref,
  title: title,
  mimeType: zipMimeType,
  build: () async => packDiary(
    from,
    await ref
        .read(exportFilesProvider)
        .newFile(diaryCopyFileName(DateTime.now())),
  ),
);

/// Shows [error] as an import problem, whatever its type, with an optional
/// [note] on what to do next.
Future<void> showImportProblem(
  BuildContext context,
  Exception error, {
  String? note,
}) => showImportError(
  context,
  note: note,
  error is ImportException
      ? error
      : const ImportException(ImportProblem.failed),
);

/// The "Import a backup" row: the one name and icon of the import flow, on
/// the Backup & export page and in Settings while the backup is paused.
Widget importBackupTile(BuildContext context, WidgetRef ref) => ActionTile(
  icon: importIcon,
  title: context.l10n.dataImport,
  subtitle: context.l10n.dataImportHint,
  onTap: () => importBackup(context, ref),
);

/// The icon of exporting a backup; archive icons mean only Archive.
const IconData exportIcon = Icons.upload_file;

/// The icon of importing a backup.
const IconData importIcon = Icons.file_open_outlined;

/// Picks a backup file and goes on with [importPlan].
Future<void> importBackup(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final transfer = ref.read(dataTransferProvider);
  final File? file;
  try {
    file = await ref.read(fileTransferProvider).openFile();
  } on Exception catch (e) {
    if (context.mounted) await showImportProblem(context, e);
    return;
  }
  if (file == null || !context.mounted) return;
  final ImportPlan plan;
  try {
    plan = await runWithProgress(
      context,
      message: l10n.importReading,
      task: () => transfer.readImport(file!),
    );
  } on Exception catch (e) {
    if (context.mounted) await showImportProblem(context, e);
    return;
  }
  if (!context.mounted) return;
  await importPlan(context, ref, plan);
}

/// The one import continuation, for a backup from the file picker, from
/// the backup guard and from Drive's version list: shows what [plan] holds,
/// imports it (merge or replace); the result SnackBar offers Undo. [restore]
/// marks a plan read from the backup location: any later Undo of it (SnackBar
/// or the persistent row, also after a restart) holds the automatic backup
/// again (ADR-0053). Returns true when the import was applied.
Future<bool> importPlan(
  BuildContext context,
  WidgetRef ref,
  ImportPlan plan, {
  bool restore = false,
}) async {
  final l10n = context.l10n;
  final transfer = ref.read(dataTransferProvider);
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final mode = await showImportSheet(context, plan);
  if (mode == null || !context.mounted) return false;
  try {
    await runWithProgress(
      context,
      message: l10n.importApplying,
      task: () => transfer.applyImport(plan, mode, restore: restore),
    );
  } on Exception catch (e) {
    if (context.mounted) await showImportProblem(context, e);
    return false;
  } finally {
    container.invalidate(importSnapshotDateProvider);
  }
  // The SnackBar is built now, in the language just applied, and never
  // touches the page again: it must work after the user left it.
  final after = mode == ImportMode.replace
      ? l10nFor(plan.settings, l10n)
      : l10n;
  snackOn(
    messenger,
    mode == ImportMode.merge ? after.importMerged : after.importReplaced,
    action: SnackBarAction(
      label: after.commonUndo,
      onPressed: () => unawaited(
        _undo(context, l10n: after, messenger: messenger, container: container),
      ),
    ),
  );
  return true;
}

/// The persistent row replaces all the data with one tap, so it asks first
/// (the SnackBar Undo right after an import does not).
Future<void> confirmUndo(BuildContext context, {required String date}) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context);
  final ok = await showConfirmDialog(
    context: context,
    title: l10n.importUndoConfirmTitle(date),
    message: l10n.importUndoConfirmMessage,
    confirmLabel: l10n.commonUndo,
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  await _undo(context, l10n: l10n, messenger: messenger, container: container);
}

/// Swaps the data with the copy from before the last import (the current data
/// becomes the new copy, so this can be undone too). Everything it needs is
/// passed in: [context] is only used (if still mounted) to show progress, so
/// Undo still works from a SnackBar after leaving the page. Undoing a restore
/// from the backup location holds the automatic backup, so the data from
/// before the restore never overwrites that backup (ADR-0053).
Future<void> _undo(
  BuildContext context, {
  required AppLocalizations l10n,
  required ScaffoldMessengerState messenger,
  required ProviderContainer container,
}) async {
  final transfer = container.read(dataTransferProvider);
  final bool restore;
  try {
    restore = context.mounted
        ? await runWithProgress(
            context,
            message: l10n.importApplying,
            task: transfer.undoLastImport,
          )
        : await transfer.undoLastImport();
  } on Exception catch (e) {
    final problem = e is ImportException
        ? e
        : const ImportException(ImportProblem.failed);
    if (context.mounted) {
      await showImportError(context, problem);
    } else {
      snackOn(messenger, importErrorMessage(l10n, problem));
    }
    return;
  } finally {
    container.invalidate(importSnapshotDateProvider);
  }
  if (restore) {
    try {
      await container.read(backupServiceProvider).pause();
    } on Exception {
      snackOn(messenger, l10n.commonSaveError);
      return;
    }
  }
  snackOn(messenger, l10n.importUndone);
}
