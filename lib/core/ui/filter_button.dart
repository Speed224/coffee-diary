import 'package:material_ui/material_ui.dart';

/// The icon-only button that opens a screen's filters, named by [tooltip].
///
/// With no filter on ([count] 0) it stays neutral and unlabelled; with any
/// on it takes the primary container colour and a count badge, so active
/// filters are seen at a glance. Always an app bar action, top right (owner,
/// 2026-12-10), placed after the sort button when a screen has one.
class FilterButton extends StatelessWidget {
  /// Creates the button.
  const FilterButton({
    required this.count,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  /// How many filters are on; 0 for none.
  final int count;

  /// Tooltip and semantic label.
  final String tooltip;

  /// Opens the filters.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = count > 0;
    final background = scheme.primaryContainer;
    final foreground = scheme.onPrimaryContainer;
    final icon = Badge(
      isLabelVisible: active,
      label: Text('$count'),
      child: const Icon(Icons.tune),
    );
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
