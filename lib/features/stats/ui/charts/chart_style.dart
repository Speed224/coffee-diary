import 'package:material_ui/material_ui.dart';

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
    required this.track,
    required this.grid,
    required this.tick,
    required this.label,
    required this.textScaler,
  });

  /// Reads the style from the nearest [Theme] and [MediaQuery].
  factory ChartStyle.of(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ChartStyle(
      bar: scheme.secondary,
      barSelected: scheme.tertiary,
      track: scheme.surfaceContainerHighest,
      grid: scheme.outlineVariant,
      tick: scheme.onSurface,
      label: (theme.textTheme.labelSmall ?? const TextStyle()).copyWith(
        color: scheme.onSurfaceVariant,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      textScaler: MediaQuery.textScalerOf(context),
    );
  }

  /// Bars and the middle-half box.
  final Color bar;

  /// The selected bar.
  final Color barSelected;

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

  /// Measures [text] drawn with [label] and [textScaler].
  TextPainter measure(String text) => TextPainter(
    text: TextSpan(text: text, style: label),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
    maxLines: 1,
  )..layout();
}
