import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Colors and text styles of every chart: the only place charts read them.
///
/// All values come from the theme's [ColorScheme] and [TextTheme], so light
/// and dark follow the theme; never put a hex value in a chart.
@immutable
class ChartStyle {
  /// Creates a style from explicit values (tests, previews).
  const ChartStyle({
    required this.bar,
    required this.barSelected,
    required this.band,
    required this.track,
    required this.grid,
    required this.tick,
    required this.label,
    required this.textScaler,
    required this.mapLand,
    required this.mapBorder,
    required this.mapScale,
    required this.mapSelected,
    required this.mapDotOutline,
  });

  /// Reads the style from the nearest [Theme] and [MediaQuery].
  factory ChartStyle.of(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = theme.extension<AppColors>()!;
    return ChartStyle(
      bar: scheme.secondary,
      barSelected: scheme.tertiary,
      band: scheme.tertiary.withValues(alpha: 0.18),
      track: scheme.surfaceContainerHighest,
      grid: scheme.outlineVariant,
      tick: scheme.onSurface,
      label: (theme.textTheme.labelSmall ?? const TextStyle()).copyWith(
        color: scheme.onSurfaceVariant,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      textScaler: MediaQuery.textScalerOf(context),
      mapLand: scheme.surfaceContainerHighest,
      mapBorder: scheme.outlineVariant,
      mapScale: [
        for (var i = 0; i < 5; i++)
          Color.lerp(colors.mapFew, colors.mapMany, i / 4)!,
      ],
      mapSelected: scheme.onSurface,
      mapDotOutline: scheme.surface,
    );
  }

  /// Bars and the middle-half box.
  final Color bar;

  /// The selected bar.
  final Color barSelected;

  /// The target band drawn behind the bars (translucent, hairline-like).
  final Color band;

  /// Background of a bar-out-of-total and of a range bar.
  final Color track;

  /// Gridlines.
  final Color grid;

  /// The median tick.
  final Color tick;

  /// Axis and value labels (unscaled size; apply [textScaler] when painting).
  final TextStyle label;

  /// The user's text scale, for text drawn by a painter.
  final TextScaler textScaler;

  /// Land of the origins map (countries without brews).
  final Color mapLand;

  /// Country borders of the origins map.
  final Color mapBorder;

  /// The five shades of the origins map, lightest (1 step) to darkest.
  final List<Color> mapScale;

  /// Outline of the selected country.
  final Color mapSelected;

  /// Thin ring around the dot of a small country.
  final Color mapDotOutline;

  /// Measures [text] drawn with [label] and [textScaler].
  TextPainter measure(String text) => TextPainter(
    text: TextSpan(text: text, style: label),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
    maxLines: 1,
  )..layout();
}
