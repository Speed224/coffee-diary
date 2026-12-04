import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/export/import_reader.dart';
import '../../../core/export/importer.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/safe_bottom.dart';
import '../../../core/ui/tokens.dart';

/// Shows what a backup contains and asks how to import it.
///
/// Returns [ImportMode.merge], or [ImportMode.replace] once the user has
/// confirmed it (the confirmation sits above the sheet, so cancelling it
/// leaves the sheet open); null when dismissed.
Future<ImportMode?> showImportSheet(BuildContext context, ImportPlan plan) =>
    showSafeSheet<ImportMode>(
      context: context,
      builder: (_) => _ImportSheet(plan),
    );

class _ImportSheet extends StatelessWidget {
  const _ImportSheet(this.plan);

  final ImportPlan plan;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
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
                  Text(l10n.importTitle, style: theme.textTheme.titleMedium),
                  const SizedBox(height: Spacing.xs),
                  BackupSummary(plan),
                  const SizedBox(height: Spacing.m),
                  Text(l10n.importMergeHint),
                ],
              ),
            ),
            HandedActionArea(
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(ImportMode.merge),
                child: Text(l10n.importMerge),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.edgeSafe),
              child: Text(l10n.importReplaceHint),
            ),
            HandedActionArea(
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  final ok = await showConfirmDialog(
                    context: context,
                    title: l10n.importReplaceConfirmTitle,
                    message: l10n.importReplaceConfirmMessage,
                    confirmLabel: l10n.importReplaceConfirm,
                    destructive: true,
                  );
                  if (ok) navigator.pop(ImportMode.replace);
                },
                child: Text(l10n.importReplace),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What a backup holds: "Made on {date} · app {version}" (when known) and the
/// counts line. Shared by the import sheet and the Drive found sheet.
class BackupSummary extends StatelessWidget {
  /// Creates the summary of [plan].
  const BackupSummary(this.plan, {super.key});

  /// The backup read from the file.
  final ImportPlan plan;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = Theme.of(context).textTheme.bodyMedium;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final made = plan.exportedAt;
    final version = plan.appVersion;
    final counts = [
      l10n.importCountCoffees(plan.count('coffees')),
      l10n.importCountBags(plan.count('lots')),
      l10n.importCountBrews(plan.count('brews')),
      l10n.importCountRatings(plan.count('ratings')),
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (made != null && version != null) ...[
          Text(
            l10n.importMadeOn(
              DateFormat.yMMMd(locale).add_Hm().format(made.toLocal()),
              version,
            ),
            style: style,
          ),
          const SizedBox(height: Spacing.xs),
        ],
        Text(counts, style: style),
      ],
    );
  }
}
