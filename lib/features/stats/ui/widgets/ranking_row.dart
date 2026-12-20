import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/charts/chart_style.dart';
import '../../../../core/ui/tokens.dart';

/// One row of a ranking (average score by coffee, method, origin, roaster):
/// name with an optional detail line, a bar filled to [fraction] over a
/// track, the [value] and a small [caption] ("12 rated") at the end.
///
/// At least 48 dp tall; tappable only with [onTap]. The row reads as its
/// texts in order; the bar is decorative.
class RankingRow extends StatelessWidget {
  /// Creates a row; texts are already localized.
  const RankingRow({
    required this.label,
    required this.fraction,
    required this.value,
    this.detail,
    this.caption,
    this.onTap,
    super.key,
  });

  /// Name of the item.
  final String label;

  /// Second line under the name (e.g. the roaster).
  final String? detail;

  /// Bar fill, 0-1 (clamped).
  final double fraction;

  /// Figure at the end ("8.4").
  final String value;

  /// Small line under the figure ("12 rated").
  final String? caption;

  /// Makes the row tappable.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = ChartStyle.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.s),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
                if (detail != null)
                  Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
                const SizedBox(height: Spacing.xs),
                ExcludeSemantics(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(Spacing.xs),
                    child: ColoredBox(
                      color: style.track,
                      child: FractionallySizedBox(
                        widthFactor: fraction.clamp(0.0, 1.0),
                        alignment: AlignmentDirectional.centerStart,
                        child: ColoredBox(
                          color: style.bar,
                          child: const SizedBox(height: Spacing.s),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Spacing.m),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontFeatures: style.label.fontFeatures,
                ),
              ),
              if (caption != null) Text(caption!, style: muted),
            ],
          ),
        ],
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Sizes.minTouch),
      child: onTap == null ? row : InkWell(onTap: onTap, child: row),
    );
  }
}
