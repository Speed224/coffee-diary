import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// A non-scrolling, drag-to-reorder list for a form section (the pours and the
/// guided steps of a recipe): rows carry their own `ReorderHandle`, [onMove]
/// receives the dragged row's index and the index it must end at.
class ReorderList<T> extends StatelessWidget {
  /// Creates the list over [items]; [keyOf] keeps each row's state while rows
  /// move.
  const ReorderList({
    required this.items,
    required this.keyOf,
    required this.onMove,
    required this.itemBuilder,
    super.key,
  });

  /// The rows' data, in order.
  final List<T> items;

  /// A stable key per item.
  final Key Function(T item) keyOf;

  /// Moves the row at `from` so that it ends at `to`.
  final void Function(int from, int to) onMove;

  /// Builds row `index`; put a `ReorderHandle(index: index)` in it.
  final Widget Function(BuildContext context, int index, T item) itemBuilder;

  @override
  Widget build(BuildContext context) => ReorderableListView(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    buildDefaultDragHandles: false,
    onReorderItem: onMove,
    children: [
      for (final (i, e) in items.indexed)
        Padding(
          key: keyOf(e),
          padding: const EdgeInsets.only(bottom: Spacing.s),
          child: itemBuilder(context, i, e),
        ),
    ],
  );
}
