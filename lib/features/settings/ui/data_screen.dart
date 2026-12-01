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
import '../../../core/ui/snack.dart';
import 'backup_location_section.dart';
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
          ...backupSection(context, ref, state, locale),
        ],
      ),
    );
  }
}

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
      snack(context, l10n.exportSaved);
    }
  } on Exception {
    if (context.mounted) snack(context, l10n.exportFailed);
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
      snackOn(messenger, importErrorMessage(l10n, problem));
    }
    return;
  } finally {
    container.invalidate(importSnapshotDateProvider);
  }
  snackOn(messenger, l10n.importUndone);
}
