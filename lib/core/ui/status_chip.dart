import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'tokens.dart';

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
  const StatusChip({
    required this.label,
    required this.tone,
    this.dense = false,
    super.key,
  });

  /// Short text.
  final String label;

  /// Color meaning.
  final StatusTone tone;

  /// Tighter height and padding, for non-interactive uses such as the share
  /// card image.
  final bool dense;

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
      visualDensity: dense
          ? const VisualDensity(horizontal: -4, vertical: -4)
          : VisualDensity.compact,
      padding: dense ? EdgeInsets.zero : null,
      labelPadding: dense
          ? const EdgeInsets.symmetric(horizontal: Spacing.s)
          : null,
      materialTapTargetSize: dense ? MaterialTapTargetSize.shrinkWrap : null,
    );
  }
}
