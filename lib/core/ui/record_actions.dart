import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../db/repository_exceptions.dart';
import '../l10n/l10n.dart';
import 'confirm_dialog.dart';
import 'snack.dart';
import 'tokens.dart';

/// The question asked before an [EntityAction] runs.
class EntityConfirm {
  /// Creates a confirmation; [destructive] paints the button with the error color.
  const EntityConfirm({
    required this.title,
    required this.confirmLabel,
    this.message,
    this.destructive = false,
  });

  /// Dialog title.
  final String title;

  /// Optional body text.
  final String? message;

  /// Label of the confirming button.
  final String confirmLabel;

  /// Whether the action deletes something.
  final bool destructive;
}

/// An item of a record's menu (edit, share, archive, delete, ...).
class EntityAction {
  /// Creates an action; [confirm] is asked first when set.
  const EntityAction({
    required this.label,
    required this.onSelected,
    this.icon,
    this.confirm,
  });

  /// Menu text.
  final String label;

  /// Optional leading icon.
  final IconData? icon;

  /// Runs the action. `InUseException` and other `Exception`s are reported by
  /// [runEntityAction]; the action itself needs no try/catch.
  final Future<void> Function(BuildContext context) onSelected;

  /// Optional confirmation shown before [onSelected].
  final EntityConfirm? confirm;

  /// Whether the item is painted as destructive (its confirm is).
  bool get destructive => confirm?.destructive ?? false;
}

/// Archive / Unarchive: the one "keep it but hide it" action of every list
/// (grinders, waters, brew methods, bags), with the archive icons. A list
/// with its own words passes [archiveLabel] / [unarchiveLabel].
EntityAction archiveAction({
  required bool archived,
  required AppLocalizations l10n,
  required Future<void> Function() onToggle,
  String? archiveLabel,
  String? unarchiveLabel,
}) => EntityAction(
  icon: archived ? Icons.unarchive_outlined : Icons.archive_outlined,
  label: archived
      ? unarchiveLabel ?? l10n.commonUnarchive
      : archiveLabel ?? l10n.commonArchive,
  onSelected: (_) => onToggle(),
);

/// Runs [action]: the optional confirm, then [EntityAction.onSelected];
/// `InUseException` shows [inUseMessage], any other `Exception` shows
/// `commonSaveError`, both in a SnackBar.
Future<void> runEntityAction(
  BuildContext context,
  EntityAction action, {
  String? inUseMessage,
}) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  void show(String text) => snackOn(messenger, text);
  try {
    final confirm = action.confirm;
    if (confirm != null) {
      final ok = await showConfirmDialog(
        context: context,
        title: confirm.title,
        message: confirm.message,
        confirmLabel: confirm.confirmLabel,
        destructive: confirm.destructive,
      );
      if (!ok || !context.mounted) return;
    }
    await action.onSelected(context);
  } on InUseException {
    show(inUseMessage ?? l10n.commonSaveError);
  } on Exception {
    show(l10n.commonSaveError);
  }
}

/// The menu entries of [actions], shared by the three dots and long press.
List<PopupMenuEntry<EntityAction>> _entries(
  BuildContext context,
  List<EntityAction> actions,
) {
  final error = Theme.of(context).colorScheme.error;
  return [
    for (final a in actions)
      PopupMenuItem(
        value: a,
        child: Row(
          spacing: Spacing.m,
          children: [
            if (a.icon != null)
              Icon(a.icon, color: a.destructive ? error : null),
            // Long labels (Italian, large text) wrap instead of overflowing.
            Flexible(
              child: Text(
                a.label,
                style: a.destructive ? TextStyle(color: error) : null,
              ),
            ),
          ],
        ),
      ),
  ];
}

/// The three-dot button of a record; the same items as [RecordActions].
class RecordActionsButton extends StatelessWidget {
  /// Creates the button; [inUseMessage] as in [runEntityAction].
  const RecordActionsButton({
    required this.actions,
    this.inUseMessage,
    super.key,
  });

  /// Menu items.
  final List<EntityAction> actions;

  /// SnackBar text when an action throws `InUseException`.
  final String? inUseMessage;

  @override
  Widget build(BuildContext context) => PopupMenuButton<EntityAction>(
    // On the root navigator, above the shell's FABs (the menu has precedence).
    useRootNavigator: true,
    onSelected: (a) => runEntityAction(context, a, inUseMessage: inUseMessage),
    itemBuilder: (context) => _entries(context, actions),
  );
}

/// Makes [child] open its record menu on long press, at the press position,
/// with haptic feedback; screen readers get the items as custom actions.
class RecordActions extends StatelessWidget {
  /// Creates the wrapper; no menu when [actions] is empty.
  const RecordActions({
    required this.actions,
    required this.child,
    this.inUseMessage,
    super.key,
  });

  /// Menu items.
  final List<EntityAction> actions;

  /// SnackBar text when an action throws `InUseException`.
  final String? inUseMessage;

  /// The record (keeps its own tap).
  final Widget child;

  void _run(BuildContext context, EntityAction a) =>
      unawaited(runEntityAction(context, a, inUseMessage: inUseMessage));

  Future<void> _open(BuildContext context, Offset global) async {
    unawaited(Feedback.forLongPress(context));
    // The root overlay: the menu opens above the shell's FABs.
    final overlay =
        Overlay.of(context, rootOverlay: true).context.findRenderObject()!
            as RenderBox;
    final at = overlay.globalToLocal(global);
    final picked = await showMenu<EntityAction>(
      context: context,
      useRootNavigator: true,
      position: RelativeRect.fromRect(
        at & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: _entries(context, actions),
    );
    if (picked != null && context.mounted) _run(context, picked);
  }

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return child;
    return Semantics(
      customSemanticsActions: {
        for (final a in actions)
          CustomSemanticsAction(label: a.label): () => _run(context, a),
      },
      child: GestureDetector(
        onLongPressStart: (d) => unawaited(_open(context, d.globalPosition)),
        child: child,
      ),
    );
  }
}
