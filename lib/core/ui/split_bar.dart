import 'package:material_ui/material_ui.dart';

import '../brew/blend.dart';
import '../l10n/l10n.dart';
import 'theme.dart';
import 'tokens.dart';

/// A bar split into one segment per part, sized by its value, with a legend
/// "name 67 %" under it (the share of each coffee in a blend).
///
/// Colours come from `AppColors.splitColors` in order. It draws nothing when
/// fewer than two parts have a value above zero; a part with no value keeps
/// its legend entry (0 %) but no segment.
class SplitBar extends StatelessWidget {
  /// Creates the bar from [parts] (label and value, e.g. grams).
  const SplitBar({required this.parts, this.semanticLabel, super.key});

  /// The parts, in order; the colour of a part is the one at its index.
  final List<({String label, double value})> parts;

  /// What a screen reader says; defaults to "Blend: Etiopia 67 %, ...".
  final String? semanticLabel;

  /// Height of the bar.
  static const double barHeight = 8;

  /// Gap between two segments.
  static const double gap = 2;

  /// Diameter of a legend swatch.
  static const double swatch = 10;

  @override
  Widget build(BuildContext context) {
    if (parts.where((p) => p.value > 0).length < 2) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context).splitColors;
    final percents = blendPercents([for (final p in parts) p.value]);
    final entries = [
      for (var i = 0; i < parts.length; i++)
        l10n.brewBlendShare(parts[i].label, percents[i]),
    ];
    return Semantics(
      container: true,
      label: semanticLabel ?? l10n.brewBlendSemantics(entries.join(', ')),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Spacing.s,
        children: [
          SizedBox(
            height: barHeight,
            child: Row(
              // Stretch: a segment has no child, so without it the Row's
              // loose height would shrink it to nothing.
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: [
                for (var i = 0; i < parts.length; i++)
                  if (parts[i].value > 0)
                    Expanded(
                      // Flex is an int: thousandths keep 0.1 g precision.
                      flex: (parts[i].value * 1000).round().clamp(1, 1 << 30),
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: colors[i % colors.length],
                          shape: const StadiumBorder(),
                        ),
                      ),
                    ),
              ],
            ),
          ),
          Wrap(
            spacing: Spacing.m,
            runSpacing: Spacing.xs,
            children: [
              for (var i = 0; i < parts.length; i++)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: Spacing.xs + 2,
                  children: [
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: colors[i % colors.length],
                        shape: const CircleBorder(),
                      ),
                      child: const SizedBox.square(dimension: swatch),
                    ),
                    Flexible(
                      child: Text(
                        entries[i],
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
