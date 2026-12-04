import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Centered icon, title and hint for an empty list, with an optional action.
class EmptyState extends StatelessWidget {
  /// Creates an empty state.
  const EmptyState({
    required this.icon,
    required this.title,
    this.message,
    this.action,
    super.key,
  });

  /// Illustrative icon.
  final IconData icon;

  /// Short headline.
  final String title;

  /// Optional one-line hint.
  final String? message;

  /// Optional button (place primary actions with the handedness kit instead).
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Centred when it fits; scrolls instead of overflowing at large text.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
          ),
          child: Center(child: _content(theme)),
        ),
      ),
    );
  }

  Widget _content(ThemeData theme) => Padding(
    padding: const EdgeInsets.all(Spacing.xl),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Icon(
            icon,
            size: Sizes.emptyStateIcon,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: Spacing.m),
        Text(
          title,
          style: theme.textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        if (message != null) ...[
          const SizedBox(height: Spacing.s),
          Text(
            message!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
        if (action != null) ...[const SizedBox(height: Spacing.l), action!],
      ],
    ),
  );
}
