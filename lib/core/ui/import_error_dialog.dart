import 'package:material_ui/material_ui.dart';

import '../export/import_exception.dart';
import '../l10n/l10n.dart';
import 'tokens.dart';

/// The localized reason of an import problem.
String importErrorMessage(AppLocalizations l10n, ImportException e) =>
    switch (e.problem) {
      ImportProblem.unreadable => l10n.importErrorUnreadable,
      ImportProblem.notBackup => l10n.importErrorNotBackup,
      ImportProblem.newerVersion => l10n.importErrorNewer(e.version ?? 0),
      ImportProblem.tooLarge => l10n.importErrorTooLarge,
      ImportProblem.invalidData => l10n.importErrorInvalid,
      ImportProblem.brokenReference => l10n.importErrorBrokenLink,
      ImportProblem.failed => l10n.importErrorFailed,
    };

/// Shows why a file could not be imported. A dialog, never a SnackBar: it
/// must not hide behind a sheet.
/// [note] adds what to do next.
Future<void> showImportError(
  BuildContext context,
  ImportException error, {
  String? note,
}) {
  final l10n = context.l10n;
  final table = error.table;
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.importErrorTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(importErrorMessage(l10n, error)),
          if (note != null) ...[const SizedBox(height: Spacing.s), Text(note)],
          if (table != null) ...[
            const SizedBox(height: Spacing.s),
            Text(
              l10n.importErrorDetails(table, error.row ?? '–'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    ),
  );
}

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
