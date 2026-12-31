import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../export/export_files.dart';
import '../export/export_names.dart';
import '../export/export_providers.dart';
import '../l10n/l10n.dart';
import 'choice_sheet.dart';
import 'progress_dialog.dart';
import 'snack.dart';

/// The icon of exporting a backup; archive icons mean only Archive.
const IconData exportIcon = Icons.upload_file;

/// The icon of importing a backup.
const IconData importIcon = Icons.file_open_outlined;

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

/// Shares or saves the ZIP that [pack] makes of the diary files as they are
/// (ADR-0064): a diary that does not open cannot be exported.
Future<bool> copyDiaryFiles(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required Future<File> Function(File target) pack,
}) => shareOrSave(
  context,
  ref,
  title: title,
  mimeType: zipMimeType,
  build: () async => pack(
    await ref
        .read(exportFilesProvider)
        .newFile(diaryCopyFileName(DateTime.now())),
  ),
);
