import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/backup/backup_providers.dart';
import '../../../core/backup/backup_state.dart';
import '../../../core/export/data_transfer.dart';
import '../../../core/export/export_providers.dart';
import '../../../core/export/import_exception.dart';
import '../../../core/export/import_reader.dart';
import '../../../core/export/importer.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/file_transfer.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/ui/action_tile.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/progress_dialog.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/setting_tile.dart';
import 'backup_status.dart';
import 'import_error_dialog.dart';
import 'import_sheet.dart';

/// Backup and export: export files, restore a backup, automatic backup.
class DataScreen extends ConsumerWidget {
  /// Creates the screen.
  const DataScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final state = ref.watch(backupStateProvider).value ?? const BackupState();
    final snapshot = ref.watch(importSnapshotDateProvider).value;
    final location = state.location;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.dataTitle)),
      body: ListView(
        children: [
          SectionHeader(l10n.dataSectionExport),
          ActionTile(
            icon: Icons.archive_outlined,
            title: l10n.dataExportBackup,
            subtitle: l10n.dataExportBackupHint,
            onTap: () => _export(context, ref, csv: false),
          ),
          ActionTile(
            icon: Icons.table_chart_outlined,
            title: l10n.dataExportCsv,
            subtitle: l10n.dataExportCsvHint,
            onTap: () => _export(context, ref, csv: true),
          ),
          SectionHeader(l10n.dataSectionRestore),
          ActionTile(
            icon: Icons.unarchive_outlined,
            title: l10n.dataImport,
            subtitle: l10n.dataImportHint,
            onTap: () => _import(context, ref),
          ),
          if (snapshot != null)
            ActionTile(
              icon: Icons.undo,
              title: l10n.dataUndoImport,
              subtitle: l10n.dataUndoImportHint(
                DateFormat.yMMMd(locale).add_Hm().format(snapshot),
              ),
              onTap: () => unawaited(
                _confirmUndo(
                  context,
                  date: DateFormat.yMMMd(locale).add_Hm().format(snapshot),
                ),
              ),
            ),
          SectionHeader(l10n.dataSectionBackup),
          ActionTile(
            icon: Icons.folder_outlined,
            title: l10n.backupLocation,
            subtitle:
                location?.label ??
                (Platform.isIOS
                    ? l10n.backupLocationHintIos
                    : l10n.backupLocationNone),
            onTap: () => _chooseLocation(context, ref),
          ),
          if (location != null) ...[
            SettingTile<bool>(
              title: l10n.backupAuto,
              subtitle: l10n.backupAutoHint,
              icon: Icons.sync,
              value: state.auto,
              onChanged: (on) => _guard(
                context,
                () => ref.read(backupServiceProvider).setAuto(on),
              ),
            ),
            ActionTile(
              icon: Icons.backup_outlined,
              title: l10n.backupNow,
              subtitle: backupStatusText(l10n, state, locale, showOff: false),
              error: state.lastError != null,
              onTap: state.running ? null : () => _backUpNow(context, ref),
            ),
            ActionTile(
              icon: Icons.link_off,
              title: l10n.backupForget,
              onTap: () => _forget(context, ref),
            ),
          ],
        ],
      ),
    );
  }
}

void _snack(BuildContext context, String message, {SnackBarAction? action}) =>
    _snackOn(ScaffoldMessenger.of(context), message, action: action);

void _snackOn(
  ScaffoldMessengerState messenger,
  String message, {
  SnackBarAction? action,
}) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message), action: action));

/// The strings in the language [settings] will apply; [fallback] when they
/// follow the system or name a language the app doesn't ship.
AppLocalizations _l10nFor(AppSettings settings, AppLocalizations fallback) {
  final locale = settings.locale;
  if (locale == null ||
      !AppLocalizations.supportedLocales.any(
        (l) => l.languageCode == locale.languageCode,
      )) {
    return fallback;
  }
  return lookupAppLocalizations(locale);
}

/// Runs [action]; a failure shows [message] (default: the export failure).
Future<void> _guard(
  BuildContext context,
  Future<void> Function() action, {
  String? message,
}) async {
  final text = message ?? context.l10n.exportFailed;
  try {
    await action();
  } on Exception {
    if (context.mounted) _snack(context, text);
  }
}

Future<void> _export(
  BuildContext context,
  WidgetRef ref, {
  required bool csv,
}) async {
  final l10n = context.l10n;
  final transfer = ref.read(dataTransferProvider);
  final to = await showPickSheet<ExportDestination>(
    context: context,
    title: csv ? l10n.dataExportCsv : l10n.dataExportBackup,
    options: ExportDestination.values,
    labelOf: (d) => switch (d) {
      ExportDestination.share => l10n.exportShare,
      ExportDestination.saveAs => l10n.exportSaveAs,
    },
    iconOf: (d) => switch (d) {
      ExportDestination.share => Icons.share_outlined,
      ExportDestination.saveAs => Icons.save_alt,
    },
  );
  if (to == null || !context.mounted) return;
  try {
    final File file = await runWithProgress(
      context,
      message: l10n.exportWorking,
      task: () =>
          csv ? transfer.buildBrewsCsv(l10n) : transfer.buildBackupExport(),
    );
    final saved = await transfer.deliver(
      file,
      to.value,
      csv ? 'text/csv' : 'application/zip',
    );
    if (saved && to.value == ExportDestination.saveAs && context.mounted) {
      _snack(context, l10n.exportSaved);
    }
  } on Exception {
    if (context.mounted) _snack(context, l10n.exportFailed);
  }
}

/// Shows [error] as an import problem, whatever its type.
Future<void> _importProblem(BuildContext context, Exception error) =>
    showImportError(
      context,
      error is ImportException
          ? error
          : const ImportException(ImportProblem.failed),
    );

Future<void> _import(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final transfer = ref.read(dataTransferProvider);
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final File? file;
  try {
    file = await ref.read(fileTransferProvider).openFile();
  } on Exception catch (e) {
    if (context.mounted) await _importProblem(context, e);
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
    if (context.mounted) await _importProblem(context, e);
    return;
  }
  if (!context.mounted) return;
  final mode = await showImportSheet(context, plan);
  if (mode == null || !context.mounted) return;
  try {
    await runWithProgress(
      context,
      message: l10n.importApplying,
      task: () => transfer.applyImport(plan, mode),
    );
  } on Exception catch (e) {
    if (context.mounted) await _importProblem(context, e);
    return;
  } finally {
    container.invalidate(importSnapshotDateProvider);
  }
  // The SnackBar is built now, in the language just applied, and never
  // touches the page again: it must work after the user left it.
  final after = mode == ImportMode.replace
      ? _l10nFor(plan.settings, l10n)
      : l10n;
  _snackOn(
    messenger,
    mode == ImportMode.merge ? after.importMerged : after.importReplaced,
    action: SnackBarAction(
      label: after.commonUndo,
      onPressed: () => unawaited(
        _undo(context, l10n: after, messenger: messenger, container: container),
      ),
    ),
  );
}

/// The persistent row replaces all the data with one tap, so it asks first
/// (the SnackBar Undo right after an import does not).
Future<void> _confirmUndo(BuildContext context, {required String date}) async {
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
/// Undo still works from a SnackBar after leaving the page.
Future<void> _undo(
  BuildContext context, {
  required AppLocalizations l10n,
  required ScaffoldMessengerState messenger,
  required ProviderContainer container,
}) async {
  final transfer = container.read(dataTransferProvider);
  try {
    if (context.mounted) {
      await runWithProgress(
        context,
        message: l10n.importApplying,
        task: transfer.undoLastImport,
      );
    } else {
      await transfer.undoLastImport();
    }
  } on Exception catch (e) {
    final problem = e is ImportException
        ? e
        : const ImportException(ImportProblem.failed);
    if (context.mounted) {
      await showImportError(context, problem);
    } else {
      _snackOn(messenger, importErrorMessage(l10n, problem));
    }
    return;
  } finally {
    container.invalidate(importSnapshotDateProvider);
  }
  _snackOn(messenger, l10n.importUndone);
}

Future<void> _chooseLocation(BuildContext context, WidgetRef ref) async {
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
      _snack(context, l10n.backupDone);
    }
  } on BackupLocationRejected {
    if (context.mounted) _snack(context, l10n.backupLocationRejected);
  } on Exception {
    if (context.mounted) _snack(context, l10n.commonSaveError);
  }
}

Future<void> _backUpNow(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final service = ref.read(backupServiceProvider);
  try {
    final after = await runWithProgress(
      context,
      message: l10n.backupRunning,
      task: service.backUpNow,
    );
    if (after.lastError == null && context.mounted) {
      _snack(context, l10n.backupDone);
    }
  } on Exception {
    // The service records its own failures; this is a picker or busy error.
    if (context.mounted) _snack(context, l10n.commonSaveError);
  }
}

Future<void> _forget(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final service = ref.read(backupServiceProvider);
  final ok = await showConfirmDialog(
    context: context,
    title: l10n.backupForget,
    message: l10n.backupForgetMessage,
    confirmLabel: l10n.backupForget,
  );
  if (!ok || !context.mounted) return;
  await _guard(context, service.forgetLocation, message: l10n.commonSaveError);
}
