import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Meaning of a [StatusChip], mapped to theme roles.
enum StatusTone {
  /// Good news (green).
  positive,

  /// Needs attention soon (amber).
  warning,

  /// Something is wrong (error red).
  danger,

  /// Plain information (ink).
  neutral,
}

/// A small outlined pill with a status [label].
class StatusChip extends StatelessWidget {
  /// Creates a chip colored by [tone].
  const StatusChip({required this.label, required this.tone, super.key});

  /// Short text.
  final String label;

  /// Color meaning.
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = AppTheme.colorsOf(context);
    final (text, border) = switch (tone) {
      StatusTone.positive => (scheme.tertiary, colors.tertiaryOutline),
      StatusTone.warning => (colors.warning, colors.warningOutline),
      StatusTone.danger => (scheme.error, scheme.error),
      StatusTone.neutral => (scheme.onSurfaceVariant, scheme.outline),
    };
    return Chip(
      label: Text(label),
      labelStyle: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: text),
      side: BorderSide(color: border),
      backgroundColor: Colors.transparent,
      visualDensity: VisualDensity.compact,
    );
  }
}
