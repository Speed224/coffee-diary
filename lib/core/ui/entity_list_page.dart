import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../settings/settings_providers.dart';
import 'empty_state.dart';
import 'handed.dart';
import 'record_actions.dart';
import 'section_header.dart';
import 'tokens.dart';

export 'record_actions.dart';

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
/// `Exception` shows `commonSaveError` ([runEntityAction]); long press on a
/// row opens the same menu as its three dots ([RecordActions]).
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

  Widget _row(BuildContext context, EntityRow row) => RecordActions(
    key: ValueKey(row.id),
    actions: row.actions,
    inUseMessage: inUseMessage,
    child: ListTile(
      leading: row.icon == null ? null : Icon(row.icon),
      title: Text(row.title),
      subtitle: row.subtitle == null ? null : Text(row.subtitle!),
      onTap: row.onTap,
      trailing: _trailing(row),
    ),
  );

  Widget? _trailing(EntityRow row) {
    final menu = row.actions.isEmpty
        ? null
        : RecordActionsButton(actions: row.actions, inUseMessage: inUseMessage);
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
