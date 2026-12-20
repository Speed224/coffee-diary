import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/charts/chart_style.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/origin_stats.dart';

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

/// The metric name and the five swatches with their ranges ("1–2" …
/// "100+"), from [MapMetric.steps]. One screen-reader label describes the
/// whole scale.
class MapLegend extends StatelessWidget {
  /// Creates the legend of [metric].
  const MapLegend({this.metric = MapMetric.brews, super.key});

  /// The metric that colours the map.
  final MapMetric metric;

  /// Range text of shade [i] (0-based) of [metric] in [locale].
  static String rangeLabel(String locale, MapMetric metric, int i) {
    final steps = metric.steps;
    final format = metric.decimals == 0
        ? NumberFormat.decimalPattern(locale)
        : NumberFormat.decimalPatternDigits(
            locale: locale,
            decimalDigits: metric.decimals,
          );
    final from = steps[i];
    if (i == steps.length - 1) return '${format.format(from)}+';
    final to = steps[i + 1] - math.pow(10, -metric.decimals);
    if (to <= from) return format.format(from);
    return '${format.format(from)}–${format.format(to)}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = l10n.localeName;
    final textStyle = ChartStyle.of(context).label;
    final last = metric.steps.length - 1;
    return Semantics(
      container: true,
      label: l10n.mapLegendScale(
        l10n.mapMetric(metric.name),
        rangeLabel(locale, metric, 0),
        rangeLabel(locale, metric, last),
      ),
      child: ExcludeSemantics(
        child: Wrap(
          spacing: Spacing.m,
          runSpacing: Spacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l10n.mapMetric(metric.name), style: textStyle),
            for (var i = 0; i <= last; i++)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: Spacing.xs,
                children: [
                  MapScaleSwatch(shade: i + 1),
                  Text(rangeLabel(locale, metric, i), style: textStyle),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
