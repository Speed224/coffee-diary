import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/export/import_exception.dart';
import '../../../core/export/import_reader.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/safe_bottom.dart';
import '../../../core/ui/tokens.dart';
import 'backup_status.dart';
import 'import_error_dialog.dart';
import 'import_sheet.dart';

/// What the user picked in the Drive found sheet.
enum DriveFoundChoice {
  /// Open the usual import preview with the backup found on Drive.
  restore,

  /// Overwrite the Drive backup with this phone's data (already confirmed).
  replace,
}

/// Shown when connecting Google Drive finds a backup that is not this
/// phone's (R16): when it was saved, how big it is and what it holds, then
/// "Restore this backup" (recommended) or "Replace it with this phone's data".
///
/// [modified] and [size] come from Drive (size null when unknown); [plan] is
/// the backup read from the downloaded file, or null with a [problem] (the
/// file is unreadable: only Replace is offered). Returns the choice, or null
/// when dismissed (the backup stays on hold). Replace is confirmed above the
/// sheet, so cancelling the confirm leaves the sheet open.
Future<DriveFoundChoice?> showDriveFoundSheet(
  BuildContext context, {
  required DateTime modified,
  required ImportPlan? plan,
  int? size,
  ImportException? problem,
}) => showSafeSheet<DriveFoundChoice>(
  context: context,
  builder: (_) => DriveFoundSheet(
    modified: modified,
    size: size,
    plan: plan,
    problem: problem,
  ),
);

/// The content of [showDriveFoundSheet] (pure: no providers, no Drive calls).
class DriveFoundSheet extends StatelessWidget {
  /// Creates the sheet content.
  const DriveFoundSheet({
    required this.modified,
    required this.plan,
    this.size,
    this.problem,
    super.key,
  });

  /// When the backup on Drive was saved (any zone; shown local).
  final DateTime modified;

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
    final date = DateFormat.yMMMd(locale).add_Hm().format(modified.toLocal());
    final saved = size == null
        ? date
        : l10n.driveFoundSaved(date, formatBytes(l10n, locale, size!));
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
                  Text(
                    l10n.driveFoundTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: Spacing.xs),
                  Text(saved, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: Spacing.xs),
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
                      Navigator.of(context).pop(DriveFoundChoice.restore),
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
                    title: l10n.driveReplaceConfirmTitle,
                    message: l10n.driveReplaceConfirmMessage,
                    confirmLabel: l10n.driveReplaceConfirm,
                    destructive: true,
                  );
                  if (ok) navigator.pop(DriveFoundChoice.replace);
                },
                child: Text(l10n.driveFoundReplace),
              ),
            ),
            _Hint(l10n.driveFoundReplaceHint),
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
