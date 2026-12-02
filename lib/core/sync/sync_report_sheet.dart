import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/help_hint.dart';
import '../ui/safe_bottom.dart';
import '../ui/tokens.dart';
import 'sync_engine.dart';
import 'sync_plan.dart';

/// The line of an outcome count (the order is the enum's).
String _outcomeLine(AppLocalizations l10n, SyncOutcome o, int n) => switch (o) {
  SyncOutcome.added => l10n.syncAdded(n),
  SyncOutcome.updated => l10n.syncUpdated(n),
  SyncOutcome.keptEdited => l10n.syncKeptEdited(n),
  SyncOutcome.keptUsed => l10n.syncKeptUsed(n),
  SyncOutcome.goneUpstream => l10n.syncGone(n),
  SyncOutcome.skippedTaken => l10n.syncSkippedTaken(n),
  SyncOutcome.skippedMissingMethod => l10n.syncSkippedMethod(n),
};

String _failureLine(AppLocalizations l10n, SourceReport s) =>
    switch (s.failure!) {
      SourceFailure.offline => l10n.syncFailOffline,
      SourceFailure.unreachable => switch (s.httpStatus) {
        final status? => l10n.syncFailHttp(status),
        null => l10n.syncFailOffline,
      },
      SourceFailure.notFound => l10n.syncFailNotFound,
      SourceFailure.invalid => l10n.syncFailInvalid,
      SourceFailure.newerFormat => l10n.syncFailNewerFormat,
      SourceFailure.insecure => l10n.syncFailInsecure,
    };

/// The lines of one source's block: its failure, or its outcomes and
/// problems.
List<String> syncReportLines(AppLocalizations l10n, SourceReport s) => [
  if (s.failure != null) _failureLine(l10n, s),
  for (final o in SyncOutcome.values)
    if ((s.counts[o] ?? 0) > 0) _outcomeLine(l10n, o, s.counts[o]!),
  for (final p in s.problems)
    p.needsNewerApp
        ? l10n.syncNeedsNewerApp(p.datasetId)
        : l10n.syncInvalid(p.datasetId, p.detail),
];

/// Opens the rules of sync ("?").
Future<void> showSyncHelp(BuildContext context) {
  final l10n = context.l10n;
  return showSafeSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) =>
        HelpSheet(title: l10n.syncHelp, children: [Text(l10n.syncHelpBody)]),
  );
}

/// Shows what a sync run did, one block per source (ADR-0043).
Future<void> showSyncReport(BuildContext context, SyncReport report) {
  final l10n = context.l10n;
  return showSafeSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final text = Theme.of(context).textTheme;
      return HelpSheet(
        title: l10n.syncOnline,
        children: [
          for (final s in report.sources)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Spacing.xs,
              children: [
                Text(s.sourceName, style: text.titleSmall),
                for (final line in syncReportLines(l10n, s)) Text(line),
              ],
            ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: HelpButton(
              tooltip: l10n.syncHelp,
              onPressed: () => showSyncHelp(context),
            ),
          ),
        ],
      );
    },
  );
}
