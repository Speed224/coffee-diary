import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'tokens.dart';

/// The drag handle of row [index] in a reorderable list. Screen readers get
/// Move up / Move down from [onMoveUp] and [onMoveDown] (null at the edges),
/// on a node named [label]; with neither, the handle is hidden from them (the
/// row's menu offers the moves, as on `EntityListPage`).
class ReorderHandle extends StatelessWidget {
  /// Creates the handle.
  const ReorderHandle({
    required this.index,
    this.onMoveUp,
    this.onMoveDown,
    this.label,
    super.key,
  });

  /// The row's index in the list.
  final int index;

  /// Moves the row up one place; null on the first row.
  final VoidCallback? onMoveUp;

  /// Moves the row down one place; null on the last row.
  final VoidCallback? onMoveDown;

  /// What screen readers call the handle (the row's name).
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final up = onMoveUp;
    final down = onMoveDown;
    final handle = ReorderableDragStartListener(
      index: index,
      child: const ExcludeSemantics(
        child: SizedBox.square(
          dimension: Sizes.minTouch,
          child: Icon(Icons.drag_handle),
        ),
      ),
    );
    if (up == null && down == null) return handle;
    return Semantics(
      container: true,
      label: label,
      customSemanticsActions: {
        CustomSemanticsAction(label: l10n.commonMoveUp): ?up,
        CustomSemanticsAction(label: l10n.commonMoveDown): ?down,
      },
      child: handle,
    );
  }
}
