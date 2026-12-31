import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/backup/drive_backup.dart';
import '../../../core/export/import_exception.dart';
import '../../../core/export/import_reader.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/file_transfer.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/import_error_dialog.dart';
import '../../../core/ui/safe_bottom.dart';
import '../../../core/ui/tokens.dart';
import 'backup_status.dart';
import 'import_sheet.dart';

/// What the user picked in the found-backup sheet.
enum FoundBackupChoice {
  /// Open the usual import preview with the backup found at the location.
  restore,

  /// Overwrite that backup with this phone's data (already confirmed).
  replace,
}

/// The texts of the found-backup sheet that depend on where the backup is.
typedef FoundBackupTexts = ({
  String title,
  String replaceHint,
  String confirmTitle,
  String confirmMessage,
});

/// The texts for a backup found at [at]: on Drive a copy is kept before a
/// replace, in a folder it is overwritten (ADR-0053).
FoundBackupTexts foundBackupTexts(AppLocalizations l10n, BackupLocation? at) =>
    DriveBackup.owns(at)
    ? (
        title: l10n.driveFoundTitle,
        replaceHint: l10n.driveFoundReplaceHint,
        confirmTitle: l10n.driveReplaceConfirmTitle,
        confirmMessage: l10n.driveReplaceConfirmMessage,
      )
    : (
        title: l10n.folderFoundTitle,
        replaceHint: l10n.folderFoundReplaceHint,
        confirmTitle: l10n.folderReplaceConfirmTitle,
        confirmMessage: l10n.folderReplaceConfirmMessage,
      );

/// Shown when choosing a backup location (Google Drive or a folder) finds a
/// backup that is not this phone's (R16): when it was saved, how big it is
/// and what it holds, then "Restore this backup" (recommended) or "Replace it
/// with this phone's data".
///
/// [modified] and [size] come from the location (null when unknown); [plan]
/// is the backup read from the copied file, or null with a [problem] (the
/// file is unreadable: only Replace is offered). Returns the choice, or null
/// when dismissed (the backup stays on hold). Replace is confirmed above the
/// sheet, so cancelling the confirm leaves the sheet open.
Future<FoundBackupChoice?> showFoundBackupSheet(
  BuildContext context, {
  required FoundBackupTexts texts,
  required ImportPlan? plan,
  DateTime? modified,
  int? size,
  ImportException? problem,
}) => showSafeSheet<FoundBackupChoice>(
  context: context,
  builder: (_) => FoundBackupSheet(
    texts: texts,
    modified: modified,
    size: size,
    plan: plan,
    problem: problem,
  ),
);

/// The content of [showFoundBackupSheet] (pure: no providers, no I/O).
class FoundBackupSheet extends StatelessWidget {
  /// Creates the sheet content.
  const FoundBackupSheet({
    required this.texts,
    required this.plan,
    this.modified,
    this.size,
    this.problem,
    super.key,
  });

  /// Title, Replace hint and Replace confirm for this location.
  final FoundBackupTexts texts;

  /// When the backup was saved (any zone; shown local); null when unknown.
  final DateTime? modified;

  /// Size in bytes; omitted from the line when null.
  final int? size;

  /// What the file holds; null when it could not be read.
  final ImportPlan? plan;

  /// Why the file could not be read; shown instead of the summary.
  final ImportException? problem;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final when = modified;
    final date = when == null
        ? null
        : DateFormat.yMMMd(locale).add_Hm().format(when.toLocal());
    final bytes = size == null ? null : formatBytes(l10n, locale, size!);
    final saved = date != null && bytes != null
        ? l10n.driveFoundSaved(date, bytes)
        : date ?? bytes;
    final shown = plan;
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.only(top: Spacing.m),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.edgeSafe),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(texts.title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: Spacing.xs),
                  if (saved != null) ...[
                    Text(saved, style: theme.textTheme.bodyMedium),
                    const SizedBox(height: Spacing.xs),
                  ],
                  if (shown != null)
                    BackupSummary(shown)
                  else if (problem != null)
                    Text(
                      importErrorMessage(l10n, problem!),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
            if (shown != null) ...[
              HandedActionArea(
                child: FilledButton(
                  onPressed: () =>
                      Navigator.of(context).pop(FoundBackupChoice.restore),
                  child: Text(l10n.driveFoundRestore),
                ),
              ),
              _Hint(l10n.driveFoundRestoreHint),
            ],
            HandedActionArea(
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  final ok = await showConfirmDialog(
                    context: context,
                    title: texts.confirmTitle,
                    message: texts.confirmMessage,
                    confirmLabel: l10n.driveReplaceConfirm,
                    destructive: true,
                  );
                  if (ok) navigator.pop(FoundBackupChoice.replace);
                },
                child: Text(l10n.driveFoundReplace),
              ),
            ),
            _Hint(texts.replaceHint),
          ],
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Spacing.edgeSafe),
    child: Text(text),
  );
}
