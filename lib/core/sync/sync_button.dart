import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/progress_dialog.dart';
import '../ui/snack.dart';
import 'sync_engine.dart';
import 'sync_providers.dart';
import 'sync_report_sheet.dart';
import 'sync_targets.dart';

/// The route of the online sources page (`AppRoutes.sources`).
const String syncSourcesPath = '/settings/sources';

/// The small, icon-only "Sync online" app-bar button (ADR-0043, owner UI
/// rule): syncs [targets] from every enabled source when tapped, never on
/// its own. Disabled while any run is going.
class SyncButton extends ConsumerWidget {
  /// Creates the button for [targets] (all of them when null).
  const SyncButton({this.targets, super.key});

  /// The `SyncTarget.key`s this screen shows; null = every target.
  final Set<String>? targets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = ref.watch(syncControllerProvider);
    final anyOn = ref.watch(anySourceEnabledProvider);
    return IconButton(
      icon: const Icon(Icons.sync),
      tooltip: context.l10n.syncOnline,
      onPressed: running || anyOn == null
          ? null
          : () => runSync(
              context,
              ref,
              targets ?? allSyncTargetKeys,
              anySourceOn: anyOn,
            ),
    );
  }
}

/// Runs a sync of [targets] behind the progress dialog, then tells the
/// result: a snackbar when offline, nothing changed or the run failed
/// unexpectedly (nothing is written then), else the sheet. With no source on
/// ([anySourceOn] false) a snackbar offers the Sources page.
Future<void> runSync(
  BuildContext context,
  WidgetRef ref,
  Set<String> targets, {
  required bool anySourceOn,
}) async {
  final l10n = context.l10n;
  if (!anySourceOn) {
    final router = GoRouter.of(context);
    snack(
      context,
      l10n.syncNoSource,
      action: SnackBarAction(
        label: l10n.syncSourcesAction,
        onPressed: () => router.push(syncSourcesPath),
      ),
    );
    return;
  }
  final controller = ref.read(syncControllerProvider.notifier);
  final status = ValueNotifier<String?>(null);
  final SyncReport? report;
  try {
    report = await runWithProgress(
      context,
      message: l10n.syncOnline,
      status: status,
      onCancel: controller.cancel,
      task: () => controller.run(
        targets,
        onProgress: (p) => status.value = p.applying
            ? l10n.syncProgressSaving
            : switch (p.datasetId) {
                final dataset? => l10n.syncProgressSource(
                  p.sourceName,
                  dataset,
                ),
                null => l10n.syncProgressConnecting(p.sourceName),
              },
      ),
    );
  } on Object catch (e) {
    // The engine reports every known failure; anything else ends here.
    debugPrint('Sync failed: $e');
    if (context.mounted) snack(context, l10n.syncFailed);
    return;
  } finally {
    status.dispose();
  }
  if (report == null || report.cancelled || !context.mounted) return;
  if (report.allOffline) {
    snack(context, l10n.syncOffline);
  } else if (!report.worthShowing) {
    snack(context, l10n.syncUpToDate);
  } else {
    await showSyncReport(context, report);
  }
}
