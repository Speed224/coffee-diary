import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/export/app_version.dart';
import '../../../core/export/import_exception.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/file_transfer.dart';
import '../../../core/recovery/diary_recovery.dart';
import '../../../core/ui/action_tile.dart';
import '../../../core/ui/coffee_mark.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/floating_action_scaffold.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/import_error_dialog.dart';
import '../../../core/ui/progress_dialog.dart';
import '../../../core/ui/share_or_save.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/tokens.dart';

/// Shown instead of the app when the diary does not open (ADR-0064). Nothing
/// here deletes data; every way out ends in [onOpened] or back on this page.
class RecoveryScreen extends ConsumerStatefulWidget {
  /// Creates the page for the launch [error].
  const RecoveryScreen({
    required this.recovery,
    required this.error,
    required this.onOpened,
    super.key,
  });

  /// Does the work.
  final DiaryRecovery recovery;

  /// What kept the diary from opening.
  final Object error;

  /// Starts the app on the diary that opened.
  final void Function(OpenedDiary diary) onOpened;

  @override
  ConsumerState<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends ConsumerState<RecoveryScreen> {
  late Object _error = widget.error;

  /// Whether a new diary could not be created either.
  bool _newFailed = false;

  /// Runs [task]; [failed] handles what it throws.
  Future<void> _run(
    Future<OpenedDiary> Function() task,
    Future<void> Function(Object error) failed,
  ) async {
    final OpenedDiary opened;
    try {
      opened = await runWithProgress(
        context,
        message: context.l10n.recoveryWorking,
        task: task,
      );
    } on Object catch (e) {
      if (mounted) await failed(e);
      return;
    }
    widget.onOpened(opened);
  }

  Future<void> _retry() => _run(widget.recovery.open, (e) async {
    setState(() {
      _error = e;
      _newFailed = false;
    });
    snack(context, context.l10n.recoveryRetryFailed);
  });

  Future<void> _noNewDiary(Object e) async => setState(() {
    _error = e;
    _newFailed = true;
  });

  Future<void> _startOver() async {
    final l10n = context.l10n;
    final ok = await showConfirmDialog(
      context: context,
      title: l10n.recoveryStartOverTitle,
      message: l10n.recoveryStartOverMessage,
      confirmLabel: l10n.recoveryStartOverAction,
    );
    if (ok && mounted) await _run(widget.recovery.startOver, _noNewDiary);
  }

  Future<void> _restore() async {
    final note = context.l10n.recoveryImportNote;
    final File? file;
    try {
      file = await ref.read(fileTransferProvider).openFile();
    } on Exception catch (e) {
      if (mounted) await showImportProblem(context, e, note: note);
      return;
    }
    if (file == null || !mounted) return;
    await _run(
      () => widget.recovery.restore(file!),
      (e) => e is ImportException
          ? showImportProblem(context, e, note: note)
          : _noNewDiary(e),
    );
  }

  void _details() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => _DetailsPage('$_error')));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return FloatingActionScaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.only(
            bottom: FloatingActionScaffold.clearance(context),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.l,
                Spacing.l,
                Spacing.l,
                Spacing.s,
              ),
              child: Column(
                children: [
                  CoffeeMark(
                    size: 72,
                    colors: theme.brightness == Brightness.dark
                        ? CoffeeMarkColors.brandDark
                        : CoffeeMarkColors.brandLight,
                  ),
                  const SizedBox(height: Spacing.m),
                  Text(
                    _newFailed ? l10n.recoveryNewTitle : l10n.recoveryTitle,
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: Spacing.s),
                  Text(
                    _newFailed ? l10n.recoveryNewMessage : l10n.recoveryMessage,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            ActionTile(
              icon: Icons.save_alt,
              title: l10n.recoverySaveCopy,
              subtitle: l10n.recoverySaveCopyHint,
              onTap: () => copyDiaryFiles(
                context,
                ref,
                title: l10n.recoverySaveCopy,
                pack: widget.recovery.pack,
              ),
            ),
            ActionTile(
              icon: importIcon,
              title: l10n.recoveryRestore,
              subtitle: l10n.dataImportHint,
              onTap: _restore,
            ),
            ActionTile(
              icon: Icons.restart_alt,
              title: l10n.recoveryStartOver,
              subtitle: l10n.recoveryStartOverHint,
              onTap: _startOver,
            ),
            ActionTile(
              icon: Icons.info_outline,
              title: l10n.recoveryDetails,
              navigates: true,
              onTap: _details,
            ),
          ],
        ),
      ),
      action: LabelFab(label: l10n.recoveryRetry, onPressed: _retry),
    );
  }
}

/// The technical error, selectable to copy it.
class _DetailsPage extends StatelessWidget {
  const _DetailsPage(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.l10n.recoveryDetails)),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Spacing.m),
        child: SelectableText('Coffee Diary $appVersion\n\n$text'),
      ),
    ),
  );
}
