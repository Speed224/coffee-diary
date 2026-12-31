import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/backup/backup_providers.dart';
import '../../../core/backup/backup_state.dart';
import '../../../core/data/local_reset.dart';
import '../../../core/export/export_providers.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/ui/action_tile.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/progress_dialog.dart';
import '../../../core/ui/safe_bottom.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/tokens.dart';
import '../../stats/data/stats_providers.dart';
import 'backup_location_section.dart';
import 'backup_status.dart';
import 'data_actions.dart';
import 'drive_restore.dart';

/// The last section of the data page: "Reset local data" (ADR-0041).
List<Widget> resetSection(BuildContext context, WidgetRef ref) {
  final l10n = context.l10n;
  return [
    SectionHeader(l10n.dataSectionReset),
    ActionTile(
      icon: Icons.delete_forever_outlined,
      title: l10n.resetLocalData,
      subtitle: l10n.resetLocalDataHint,
      destructive: true,
      onTap: () => resetLocalData(context, ref),
    ),
  ];
}

/// The Settings rows under "Backup & export" while the automatic backup is
/// paused after a reset: the restore rows, or resume.
List<Widget> pausedBackupRows(
  BuildContext context,
  WidgetRef ref,
  BackupState state,
) => [...restoreTiles(context, ref, state), resumeTile(context, ref)];

/// What the user picked in the first step.
enum _Step { backUp, saveCopy, skip }

/// Resets the local data: step 1 offers a backup (shown again when it failed
/// or was cancelled), step 2 confirms with a checkbox; then [LocalReset]
/// runs, the in-memory choices are forgotten and the app goes to the Diary.
Future<void> resetLocalData(BuildContext context, WidgetRef ref) async {
  for (var done = false; !done;) {
    final step = await showSafeSheet<_Step>(
      context: context,
      builder: (_) => const _ResetSheet(),
    );
    if (step == null || !context.mounted) return;
    final Future<bool> kept = switch (step) {
      _Step.backUp => backUpNow(context, ref),
      _Step.saveCopy => exportData(context, ref, csv: false),
      _Step.skip => Future.value(true),
    };
    done = await kept;
    if (!context.mounted) return;
  }
  final l10n = context.l10n;
  final ok = await showConfirmDialog(
    context: context,
    title: l10n.resetConfirmTitle,
    message: [
      l10n.resetConfirmMessage,
      if (ref.read(setAsideProvider).value?.isNotEmpty ?? false)
        l10n.resetConfirmSetAside,
    ].join('\n\n'),
    acknowledge: l10n.resetConfirmAcknowledge,
    confirmLabel: l10n.resetConfirmAction,
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  try {
    await runWithProgress(
      context,
      message: l10n.resetWorking,
      task: container.read(localResetProvider).run,
    );
  } on Exception {
    snackOn(messenger, l10n.resetFailed);
    return;
  } finally {
    container.invalidate(importSnapshotDateProvider);
    container.invalidate(setAsideProvider);
  }
  statsSessionProviders.forEach(container.invalidate);
  router.go(AppRoutes.diary);
  // Built now, in the language of the default settings just applied.
  snackOn(messenger, l10nFor(const AppSettings(), l10n).resetDone);
}

/// Step 1: what the reset does, the state of the backup and the ways to keep
/// a copy before going on.
class _ResetSheet extends ConsumerWidget {
  const _ResetSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final state = ref.watch(backupStateProvider).value ?? const BackupState();
    final located = state.location != null;
    final warning = !located
        ? null
        : state.failing
        ? l10n.resetSheetBackupFailed
        : state.pending
        ? l10n.resetSheetBackupStale
        : null;
    void pick(_Step step) => Navigator.of(context).pop(step);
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
                  Text(l10n.resetLocalData, style: theme.textTheme.titleMedium),
                  const SizedBox(height: Spacing.s),
                  Text(l10n.resetSheetMessage),
                  const SizedBox(height: Spacing.m),
                  Text(
                    located
                        ? l10n.resetSheetBackupFirst
                        : l10n.resetSheetNoBackup,
                  ),
                  if (located) ...[
                    const SizedBox(height: Spacing.xs),
                    Text(
                      backupStatusText(l10n, state, locale, showOff: false),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                  if (warning != null) ...[
                    const SizedBox(height: Spacing.xs),
                    Text(
                      warning,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            HandedActionArea(
              child: FilledButton(
                onPressed: () => pick(located ? _Step.backUp : _Step.saveCopy),
                child: Text(located ? l10n.backupNow : l10n.resetSaveCopy),
              ),
            ),
            if (located)
              HandedActionArea(
                child: OutlinedButton(
                  onPressed: () => pick(_Step.saveCopy),
                  child: Text(l10n.resetSaveCopy),
                ),
              ),
            HandedActionArea(
              child: TextButton(
                onPressed: () => pick(_Step.skip),
                child: Text(l10n.resetContinue),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
