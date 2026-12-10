import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'empty_state.dart';
import 'floating_action_scaffold.dart';
import 'icon_action_button.dart';
import 'record_actions.dart';
import 'reorder_handle.dart';
import 'section_header.dart';
import 'slim_progress_bar.dart';
import 'snack.dart';
import 'status_chip.dart';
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
    this.subtitleOneLine = false,
    this.leading,
    this.trailing,
    this.tag,
    this.progress,
    this.progressColor,
    this.actions = const [],
  });

  /// Stable id (keeps the row's state while the list changes).
  final String id;

  /// Main text.
  final String title;

  /// Secondary text.
  final String? subtitle;

  /// Keeps [subtitle] on one line with an ellipsis (rows of one height).
  final bool subtitleOneLine;

  /// Leading icon (an [Icon], or a method icon that may be an emoji).
  final Widget? leading;

  /// A small tag after the title (the source tag, ADR-0043).
  final Widget? tag;

  /// A slim bar between the title and the subtitle, 0 to 1 (excluded from
  /// semantics: the subtitle says the same in words); null = no bar.
  final double? progress;

  /// Colour of the [progress] bar; the theme's primary when null.
  final Color? progressColor;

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
  const EntitySection({required this.rows, this.title, this.onReorder});

  /// Header text; none when null.
  final String? title;

  /// The rows.
  final List<EntityRow> rows;

  /// Makes the rows user-ordered: each row gets a drag handle and "Move up" /
  /// "Move down" in its menu (and as screen reader actions). Called with the
  /// row ids in the new order; the rows show it until the data catches up.
  final Future<void> Function(List<String> ids)? onReorder;
}

/// A full-screen list of rows in sections with a handed add button (ADR-0012).
///
/// The page knows no entity: screens map their data to [EntitySection]s.
/// [sections] null means loading, [failed] shows a load error, and no rows at
/// all shows the empty state. Row actions run through one handler: an optional
/// confirm, then `on InUseException` shows [inUseMessage] and any other
/// `Exception` shows `commonSaveError` ([runEntityAction]); long press on a
/// row opens the same menu as its three dots ([RecordActions]). A section
/// with `onReorder` can be reordered (ADR-0038).
class EntityListPage extends ConsumerWidget {
  /// Creates the page. [onAdd] needs an [addLabel].
  const EntityListPage({
    required this.title,
    required this.sections,
    required this.emptyIcon,
    required this.emptyTitle,
    this.failed = false,
    this.emptyMessage,
    this.emptyAction,
    this.addLabel,
    this.onAdd,
    this.inUseMessage,
    this.actions = const [],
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

  /// Optional discreet action under the empty state (a link, not a button).
  final Widget? emptyAction;

  /// Label of the add button.
  final String? addLabel;

  /// Runs when the add button is tapped; no button when null.
  final VoidCallback? onAdd;

  /// Snackbar text when an action throws `InUseException`.
  final String? inUseMessage;

  /// App-bar actions: small icon-only buttons with tooltips (Sync, "?").
  final List<Widget> actions;

  /// A row; [moves] (Move up/down) join its menu and [handle] its end.
  Widget _row(
    EntityRow row, {
    List<EntityAction> moves = const [],
    Widget? handle,
  }) {
    final actions = [...moves, ...row.actions];
    return RecordActions(
      key: ValueKey(row.id),
      actions: actions,
      inUseMessage: inUseMessage,
      child: ListTile(
        leading: row.leading,
        title: TaggedLabel(label: row.title, tag: row.tag),
        subtitle: _subtitle(row),
        onTap: row.onTap,
        trailing: _trailing(row, actions, handle),
      ),
    );
  }

  Widget? _subtitle(EntityRow row) {
    final text = row.subtitle == null
        ? null
        : row.subtitleOneLine
        ? Text(
            row.subtitle!,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
          )
        : Text(row.subtitle!);
    final progress = row.progress;
    if (progress == null) return text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Spacing.xs,
      children: [
        SlimProgressBar(value: progress, color: row.progressColor),
        ?text,
      ],
    );
  }

  Widget? _trailing(EntityRow row, List<EntityAction> actions, Widget? handle) {
    final children = [
      ?row.trailing,
      ?handle,
      if (actions.isNotEmpty)
        RecordActionsButton(actions: actions, inUseMessage: inUseMessage),
    ];
    if (children.length < 2) return children.firstOrNull;
    return Row(mainAxisSize: MainAxisSize.min, children: children);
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
        action: emptyAction,
      );
    }
    // Consecutive plain sections share ONE lazy list: a sliver per section
    // builds at least one row of each, every frame's layout walks them all,
    // and the diary has a section per day (rc.7 built ~700 rows).
    final slivers = <Widget>[];
    var plain = <Object>[];
    void flush() {
      if (plain.isNotEmpty) slivers.add(_plainRows(plain));
      plain = [];
    }

    for (final s in filled) {
      if (s.onReorder case final onReorder?) {
        flush();
        if (s.title != null) {
          slivers.add(SliverToBoxAdapter(child: SectionHeader(s.title!)));
        }
        slivers.add(
          _ReorderableRows(
            key: ObjectKey(s.title),
            rows: s.rows,
            onReorder: onReorder,
            rowOf: _row,
          ),
        );
      } else {
        plain.addAll([?s.title, ...s.rows]);
      }
    }
    flush();
    return CustomScrollView(
      slivers: [
        ...slivers,
        SliverToBoxAdapter(
          child: SizedBox(
            height: onAdd == null
                ? Sizes.fabClearance
                : FloatingActionScaffold.clearance(context),
          ),
        ),
      ],
    );
  }

  /// Section titles ([String]) and [EntityRow]s, built only when on screen.
  Widget _plainRows(List<Object> items) {
    final indexOf = {
      for (final (i, item) in items.indexed)
        if (item is EntityRow) item.id: i,
    };
    return SliverList.builder(
      itemCount: items.length,
      // Rows keep their state when the list above them changes.
      findChildIndexCallback: (key) =>
          key is ValueKey<String> ? indexOf[key.value] : null,
      itemBuilder: (context, i) => switch (items[i]) {
        final EntityRow row => _row(row),
        final title => SectionHeader(title as String),
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => FloatingActionScaffold(
    appBar: AppBar(title: Text(title), actions: actions),
    body: _body(context),
    action: onAdd == null ? null : AddFab(label: addLabel!, onPressed: onAdd),
  );
}

/// The rows of a user-ordered section: a drag handle per row, and Move up /
/// Move down in its menu. Shows the new order at once, until the rows passed
/// in change.
class _ReorderableRows extends StatefulWidget {
  const _ReorderableRows({
    required this.rows,
    required this.onReorder,
    required this.rowOf,
    super.key,
  });

  final List<EntityRow> rows;
  final Future<void> Function(List<String> ids) onReorder;
  final Widget Function(
    EntityRow row, {
    List<EntityAction> moves,
    Widget? handle,
  })
  rowOf;

  @override
  State<_ReorderableRows> createState() => _ReorderableRowsState();
}

class _ReorderableRowsState extends State<_ReorderableRows> {
  /// The order just chosen, shown until the data reflects it.
  List<EntityRow>? _moved;

  @override
  void didUpdateWidget(_ReorderableRows old) {
    super.didUpdateWidget(old);
    final before = [for (final r in old.rows) r.id];
    final now = [for (final r in widget.rows) r.id];
    if (!listEquals(before, now)) _moved = null;
  }

  /// Moves the row at [from] so that it ends at index [to].
  Future<void> _move(int from, int to) async {
    final rows = [...(_moved ?? widget.rows)];
    rows.insert(to, rows.removeAt(from));
    setState(() => _moved = rows);
    final messenger = ScaffoldMessenger.of(context);
    final error = context.l10n.commonSaveError;
    try {
      await widget.onReorder([for (final r in rows) r.id]);
    } on Exception {
      if (mounted) setState(() => _moved = null);
      snackOn(messenger, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rows = _moved ?? widget.rows;
    final last = rows.length - 1;
    final surface = Theme.of(context).colorScheme.surfaceContainerHigh;
    return SliverReorderableList(
      itemCount: rows.length,
      onReorderItem: _move,
      proxyDecorator: (child, _, _) => Material(color: surface, child: child),
      itemBuilder: (context, i) => widget.rowOf(
        rows[i],
        moves: [
          if (i > 0)
            EntityAction(
              icon: Icons.arrow_upward,
              label: l10n.commonMoveUp,
              onSelected: (_) => _move(i, i - 1),
            ),
          if (i < last)
            EntityAction(
              icon: Icons.arrow_downward,
              label: l10n.commonMoveDown,
              onSelected: (_) => _move(i, i + 1),
            ),
        ],
        handle: ReorderHandle(index: i),
      ),
    );
  }
}
