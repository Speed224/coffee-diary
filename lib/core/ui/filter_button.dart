import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// The icon-only button that opens a screen's filters, named by [tooltip].
///
/// With no filter on ([count] 0) it stays neutral and unlabelled; with any
/// on it takes the primary container colour and a count badge, so active
/// filters are seen at a glance. [floating] makes it a small FAB (put it in
/// a Scaffold's `floatingActionButton` at `handedness.fabLocation`; lists
/// under it end with [Sizes.smallFabClearance]); otherwise it is an app bar
/// `IconButton` that is tinted only while filters are on.
class FilterButton extends StatelessWidget {
  /// Creates the button.
  const FilterButton({
    required this.count,
    required this.tooltip,
    required this.onPressed,
    this.floating = false,
    super.key,
  });

  /// How many filters are on; 0 for none.
  final int count;

  /// Tooltip and semantic label.
  final String tooltip;

  /// Opens the filters.
  final VoidCallback onPressed;

  /// A small floating button instead of an app bar icon.
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = count > 0;
    final background = active
        ? scheme.primaryContainer
        : scheme.surfaceContainerHighest;
    final foreground = active
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    final icon = Badge(
      isLabelVisible: active,
      label: Text('$count'),
      child: const Icon(Icons.filter_list),
    );
    if (floating) {
      return FloatingActionButton.small(
        heroTag: null,
        tooltip: tooltip,
        backgroundColor: background,
        foregroundColor: foreground,
        onPressed: onPressed,
        child: icon,
      );
    }
    return IconButton(
      icon: icon,
      tooltip: tooltip,
      style: active
          ? IconButton.styleFrom(
              backgroundColor: background,
              foregroundColor: foreground,
            )
          : null,
      onPressed: onPressed,
    );
  }
}
