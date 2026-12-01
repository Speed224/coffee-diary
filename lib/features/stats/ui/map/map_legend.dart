import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/origin_stats.dart';
import '../charts/chart_style.dart';

/// One square of the map colour scale; [shade] is 1..5 (lightest to darkest).
/// Used by the legend and by the country rows, so colours never diverge.
class MapScaleSwatch extends StatelessWidget {
  /// Creates a swatch.
  const MapScaleSwatch({required this.shade, this.size = 16, super.key});

  /// Scale class, 1..5.
  final int shade;

  /// Side in dp.
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = ChartStyle.of(context);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: style.mapScale[shade.clamp(1, style.mapScale.length) - 1],
          borderRadius: BorderRadius.circular(Spacing.xs),
          border: Border.all(color: style.mapBorder, width: 0.5),
        ),
      ),
    );
  }
}

/// Caption "Brews" and the five swatches with their ranges ("1–2" … "100+").
/// One screen-reader label describes the whole scale.
class MapLegend extends StatelessWidget {
  /// Creates the legend.
  const MapLegend({super.key});

  /// Range text of shade [i] (0-based) from [mapScaleSteps].
  static String rangeLabel(NumberFormat format, int i) {
    final from = mapScaleSteps[i];
    if (i == mapScaleSteps.length - 1) return '${format.format(from)}+';
    return '${format.format(from)}–${format.format(mapScaleSteps[i + 1] - 1)}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = NumberFormat.decimalPattern(l10n.localeName);
    final textStyle = ChartStyle.of(context).label;
    return Semantics(
      container: true,
      label: l10n.mapLegendSemantics,
      child: ExcludeSemantics(
        child: Wrap(
          spacing: Spacing.m,
          runSpacing: Spacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l10n.mapLegendTitle, style: textStyle),
            for (var i = 0; i < mapScaleSteps.length; i++)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: Spacing.xs,
                children: [
                  MapScaleSwatch(shade: i + 1),
                  Text(rangeLabel(format, i), style: textStyle),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
