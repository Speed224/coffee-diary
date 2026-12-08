import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// A full-width stadium-shaped tinted pill, content centred: a small [label] and a larger [value]
/// (e.g. "Ratio" and "1:15.0").
class RatioPill extends StatelessWidget {
  /// Creates the pill.
  const RatioPill({required this.label, required this.value, super.key});

  /// The small caption.
  final String label;

  /// The emphasised value.
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onPrimaryContainer;
    return SizedBox(
      width: double.infinity,
      child: Semantics(
        container: true,
        label: '$label $value',
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: theme.colorScheme.primaryContainer,
            shape: const StadiumBorder(),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.m,
              vertical: Spacing.s,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: Spacing.s,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(color: color),
                ),
                Text(
                  value,
                  style: theme.textTheme.titleMedium?.copyWith(color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
