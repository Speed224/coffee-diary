import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../db/repository_exceptions.dart';
import '../l10n/l10n.dart';
import '../settings/settings_providers.dart';
import 'confirm_dialog.dart';
import 'empty_state.dart';
import 'handed.dart';
import 'section_header.dart';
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

/// An item of a row's menu (hide, archive, delete, ...).
class EntityAction {
  /// Creates an action; [confirm] is asked first when set.
  const EntityAction({
    required this.label,
    required this.onSelected,
    this.confirm,
  });

  /// Menu text.
  final String label;

  /// Runs the action. `InUseException` and other `Exception`s are reported by
  /// the page; the action itself needs no try/catch.
  final Future<void> Function(BuildContext context) onSelected;

  /// Optional confirmation shown before [onSelected].
  final EntityConfirm? confirm;
}

/// A row of an [EntityListPage].
class EntityRow {
  /// Creates a row; a menu appears only when [actions] is not empty.
  const EntityRow({
    required this.id,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.icon,
    this.trailing,
    this.actions = const [],
  });

  /// Stable id (keeps the row's state while the list changes).
  final String id;

  /// Main text.
  final String title;

  /// Secondary text.
  final String? subtitle;

  /// Leading icon.
  final IconData? icon;

  /// Widget shown at the end of the row, before the menu button (a score chip,
  /// a quick action).
  final Widget? trailing;

  /// Opens the row (usually its edit form).
  final VoidCallback onTap;

  /// Menu items.
  final List<EntityAction> actions;
}

/// A group of rows, optionally under a header; empty sections are skipped.
class EntitySection {
  /// Creates a section.
  const EntitySection({required this.rows, this.title});

  /// Header text; none when null.
  final String? title;

  /// The rows.
  final List<EntityRow> rows;
}

/// A full-screen list of rows in sections with a handed add button (ADR-0012).
///
/// The page knows no entity: screens map their data to [EntitySection]s.
/// [sections] null means loading, [failed] shows a load error, and no rows at
/// all shows the empty state. Row actions run through one handler: an optional
/// confirm, then `on InUseException` shows [inUseMessage] and any other
/// `Exception` shows `commonSaveError`, both in a SnackBar on this page.
class EntityListPage extends ConsumerWidget {
  /// Creates the page. [onAdd] needs an [addLabel].
  const EntityListPage({
    required this.title,
    required this.sections,
    required this.emptyIcon,
    required this.emptyTitle,
    this.failed = false,
    this.emptyMessage,
    this.addLabel,
    this.onAdd,
    this.inUseMessage,
    super.key,
  }) : assert(onAdd == null || addLabel != null, 'onAdd needs an addLabel');

  /// App bar title.
  final String title;

  /// The sections; null while loading.
  final List<EntitySection>? sections;

  /// Show the load error instead of the list.
  final bool failed;

  /// Icon of the empty state.
  final IconData emptyIcon;

  /// Headline of the empty state.
  final String emptyTitle;

  /// Hint of the empty state.
  final String? emptyMessage;

  /// Label of the add button.
  final String? addLabel;

  /// Runs when the add button is tapped; no button when null.
  final VoidCallback? onAdd;

  /// Snackbar text when an action throws `InUseException`.
  final String? inUseMessage;

  Future<void> _run(BuildContext context, EntityAction action) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    void show(String text) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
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

  Widget _row(BuildContext context, EntityRow row) => ListTile(
    key: ValueKey(row.id),
    leading: row.icon == null ? null : Icon(row.icon),
    title: Text(row.title),
    subtitle: row.subtitle == null ? null : Text(row.subtitle!),
    onTap: row.onTap,
    trailing: _trailing(context, row),
  );

  Widget? _trailing(BuildContext context, EntityRow row) {
    final menu = row.actions.isEmpty
        ? null
        : PopupMenuButton<EntityAction>(
            onSelected: (action) => _run(context, action),
            itemBuilder: (_) => [
              for (final a in row.actions)
                PopupMenuItem(value: a, child: Text(a.label)),
            ],
          );
    final extra = row.trailing;
    if (extra == null || menu == null) return extra ?? menu;
    return Row(mainAxisSize: MainAxisSize.min, children: [extra, menu]);
  }

  Widget _body(BuildContext context) {
    final l10n = context.l10n;
    final shown = sections;
    if (failed) {
      return EmptyState(icon: Icons.error_outline, title: l10n.commonLoadError);
    }
    if (shown == null) return const Center(child: CircularProgressIndicator());
    final filled = [
      for (final s in shown)
        if (s.rows.isNotEmpty) s,
    ];
    if (filled.isEmpty) {
      return EmptyState(
        icon: emptyIcon,
        title: emptyTitle,
        message: emptyMessage,
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: Sizes.fabClearance),
      children: [
        for (final s in filled) ...[
          if (s.title != null) SectionHeader(s.title!),
          for (final r in s.rows) _row(context, r),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: _body(context),
    floatingActionButton: onAdd == null
        ? null
        : FloatingActionButton.extended(
            heroTag: null,
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: Text(addLabel!),
          ),
    floatingActionButtonLocation: ref.watch(handednessProvider).fabLocation,
  );
}
