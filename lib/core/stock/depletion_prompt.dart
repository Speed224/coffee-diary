import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/confirm_dialog.dart';
import 'depletion.dart';
import 'stock_providers.dart';

/// Tells the user about bags a change ran out (ADR-0009).
///
/// Proposed bags get an archive question; bags archived automatically get a
/// single SnackBar with the count and one Undo for all of them. Everything it needs from [context] and [ref] is read
/// before the first await, so the Undo action still works after the calling
/// screen is gone.
Future<void> resolveDepletion(
  BuildContext context,
  WidgetRef ref,
  DepletionResult result,
) async {
  if (result.isEmpty) return;
  final repo = ref.read(lotsRepositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;

  Future<void> setArchived(String id, bool archived) async {
    try {
      await repo.setArchived(id, archived);
    } on Exception {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.commonSaveError)));
    }
  }

  for (final id in result.proposed) {
    if (!context.mounted) return;
    final archive = await showConfirmDialog(
      context: context,
      title: l10n.lotDepletedTitle,
      message: l10n.lotDepletedMessage,
      confirmLabel: l10n.lotArchive,
    );
    if (archive) await setArchived(id, true);
  }
  final archived = result.archived.toList();
  if (archived.isEmpty) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(l10n.lotArchivedSnackCount(archived.length)),
        action: SnackBarAction(
          label: l10n.commonUndo,
          onPressed: () async {
            for (final id in archived) {
              await setArchived(id, false);
            }
          },
        ),
      ),
    );
}
