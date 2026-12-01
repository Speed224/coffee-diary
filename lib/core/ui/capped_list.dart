import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';

/// A column of at most [cap] items plus a "Show N more" row that expands it
/// in place; only the visible items are built.
class CappedList extends StatefulWidget {
  /// Builds [itemCount] items with [itemBuilder], showing [cap] at first.
  const CappedList({
    required this.itemCount,
    required this.itemBuilder,
    this.cap = 5,
    this.dense = false,
    super.key,
  });

  /// How many items there are.
  final int itemCount;

  /// Builds the item at an index.
  final IndexedWidgetBuilder itemBuilder;

  /// How many items show before the list is expanded.
  final int cap;

  /// Denser "Show more" row, for lists inside cards.
  final bool dense;

  @override
  State<CappedList> createState() => _CappedListState();
}

class _CappedListState extends State<CappedList> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final hidden = _expanded ? 0 : widget.itemCount - widget.cap;
    final shown = hidden > 0 ? widget.cap : widget.itemCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < shown; i++) widget.itemBuilder(context, i),
        if (hidden > 0)
          ListTile(
            dense: widget.dense,
            leading: const Icon(Icons.expand_more),
            title: Text(
              context.l10n.commonShowMore(hidden),
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            ),
            onTap: () => setState(() => _expanded = true),
          ),
      ],
    );
  }
}
