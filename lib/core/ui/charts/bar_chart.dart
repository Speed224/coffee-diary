import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import 'chart_style.dart';

/// Rounds [v] up to a "nice" axis maximum: 1, 2, 2.5 or 5 times a power of
/// ten (or 10 x). Zero and negative values give 1.
///
/// With [integer] the result is even and at least 2 (then 20, 50, 100...), so
/// the middle gridline (max / 2) is a whole number too.
double niceCeil(double v, {bool integer = false}) {
  if (integer) {
    // Small counts: the next even number (max / 2 stays whole).
    if (v <= 10) return math.max(2, (v / 2).ceil() * 2).toDouble();
    final exp = (math.log(v) / math.ln10).floor();
    final base = math.pow(10, exp).toDouble();
    for (final step in const [1.0, 2.0, 5.0, 10.0]) {
      if (v / base <= step + 1e-9) return step * base;
    }
    return 10 * base;
  }
  if (v <= 0) return 1;
  final exp = (math.log(v) / math.ln10).floor();
  final base = math.pow(10, exp).toDouble();
  final f = v / base;
  for (final step in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
    // Tolerance: v is already nice when it equals base * step.
    if (f <= step + 1e-9) return step * base;
  }
  return 10 * base;
}

/// How many bars apart axis labels must be so they never touch: the smallest
/// stride whose span is at least the widest label plus [Spacing.xs].
int labelStride(double slotWidth, double maxLabelWidth) {
  if (slotWidth <= 0) return 1;
  final needed = maxLabelWidth + Spacing.xs;
  return math.max(1, (needed / slotWidth).ceil());
}

/// Bar rectangles inside a plot of size [plot] (origin top-left): each bar is
/// 60 % of its slot, centered, growing up from the bottom; [max] is the full
/// height. A zero value gives a zero-height bar.
List<Rect> barRects(Size plot, List<double> values, double max) {
  if (values.isEmpty) return const [];
  final slot = plot.width / values.length;
  final width = slot * 0.6;
  return [
    for (var i = 0; i < values.length; i++)
      () {
        final h = max <= 0
            ? 0.0
            : (values[i] / max).clamp(0.0, 1.0) * plot.height;
        return Rect.fromLTWH(
          i * slot + (slot - width) / 2,
          plot.height - h,
          width,
          h,
        );
      }(),
  ];
}

/// A vertical bar chart: three gridlines with value labels, one bar per
/// value, axis labels thinned so they never overlap (the latest is always
/// shown), tap to select. One semantics node per bar. Never mirrored: the
/// oldest bar is on the left in every locale.
class BarChart extends StatelessWidget {
  /// Creates a chart; the three lists have the same length.
  const BarChart({
    required this.values,
    required this.axisLabels,
    required this.semanticLabels,
    required this.selected,
    required this.onSelect,
    required this.formatValue,
    this.integer = false,
    this.band,
    this.height = 160,
    super.key,
  }) : assert(values.length == axisLabels.length),
       assert(values.length == semanticLabels.length);

  /// Bar values, oldest first.
  final List<double> values;

  /// Short label under each bar (drawn only at some bars).
  final List<String> axisLabels;

  /// Full spoken label of each bar (period and value).
  final List<String> semanticLabels;

  /// Selected bar, or null.
  final int? selected;

  /// Called with the index of the tapped bar.
  final ValueChanged<int> onSelect;

  /// Formats a gridline value (already localized).
  final String Function(double) formatValue;

  /// Whole-number values (counts): gridlines are whole numbers.
  final bool integer;

  /// Target range drawn as a soft band behind the bars (same unit as
  /// [values]); the axis maximum always covers its top.
  final ({double min, double max})? band;

  /// Total height in dp, axis labels included.
  final double height;

  @override
  Widget build(BuildContext context) {
    final style = ChartStyle.of(context);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, box) {
          final geometry = _Geometry.compute(
            size: Size(box.maxWidth, height),
            style: style,
            values: values,
            axisLabels: axisLabels,
            formatValue: formatValue,
            integer: integer,
            band: band,
          );
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: values.isEmpty
                ? null
                : (d) => onSelect(geometry.indexAt(d.localPosition.dx)),
            child: CustomPaint(
              size: Size(box.maxWidth, height),
              painter: _BarPainter(
                style: style,
                geometry: geometry,
                values: values,
                axisLabels: axisLabels,
                semanticLabels: semanticLabels,
                selected: selected,
                onSelect: onSelect,
                band: band,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Size of [text] in the chart label style; the painter is disposed.
Size _measure(ChartStyle style, String text) {
  final p = style.measure(text);
  final size = p.size;
  p.dispose();
  return size;
}

/// Everything the painter and the tap handler share.
class _Geometry {
  _Geometry._({
    required this.plot,
    required this.max,
    required this.valueLabels,
    required this.stride,
    required this.labelHeight,
    required this.count,
  });

  factory _Geometry.compute({
    required Size size,
    required ChartStyle style,
    required List<double> values,
    required List<String> axisLabels,
    required String Function(double) formatValue,
    required bool integer,
    ({double min, double max})? band,
  }) {
    final peak = math.max(values.fold<double>(0, math.max), band?.max ?? 0);
    final max = niceCeil(peak, integer: integer);
    final valueLabels = [0.0, max / 2, max].map(formatValue).toList();
    final valueWidth = valueLabels
        .map((t) => _measure(style, t).width)
        .fold<double>(0, math.max);
    final labelHeight = _measure(style, '0').height;
    final left = valueWidth + Spacing.s;
    // Half a line of room above the top gridline label.
    final top = labelHeight / 2;
    final bottom = labelHeight + Spacing.xs;
    final plot = Rect.fromLTRB(
      left,
      top,
      math.max(left, size.width),
      math.max(top, size.height - bottom),
    );
    final slot = values.isEmpty ? 0.0 : plot.width / values.length;
    final maxLabel = axisLabels
        .map((t) => _measure(style, t).width)
        .fold<double>(0, math.max);
    return _Geometry._(
      plot: plot,
      max: max,
      valueLabels: valueLabels,
      stride: labelStride(slot, maxLabel),
      labelHeight: labelHeight,
      count: values.length,
    );
  }

  /// The drawing area of the bars, in widget coordinates.
  final Rect plot;
  final double max;
  final List<String> valueLabels;
  final int stride;
  final double labelHeight;
  final int count;

  double slotWidth(int n) => n == 0 ? 0 : plot.width / n;

  /// The bar nearest to [dx] (widget coordinates).
  int indexAt(double dx) {
    final slot = slotWidth(count);
    if (slot <= 0) return 0;
    return ((dx - plot.left) / slot).floor().clamp(0, count - 1);
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.style,
    required this.geometry,
    required this.values,
    required this.axisLabels,
    required this.semanticLabels,
    required this.selected,
    required this.onSelect,
    this.band,
  });

  final ({double min, double max})? band;
  final ChartStyle style;
  final _Geometry geometry;
  final List<double> values;
  final List<String> axisLabels;
  final List<String> semanticLabels;
  final int? selected;
  final ValueChanged<int> onSelect;

  @override
  void paint(Canvas canvas, Size size) {
    final g = geometry;
    final plot = g.plot;
    final band = this.band;
    if (band != null && g.max > 0 && band.max > band.min) {
      double y(double v) =>
          plot.bottom - (v / g.max).clamp(0.0, 1.0) * plot.height;
      canvas.drawRect(
        Rect.fromLTRB(plot.left, y(band.max), plot.right, y(band.min)),
        Paint()..color = style.band,
      );
    }
    final line = Paint()
      ..color = style.grid
      ..strokeWidth = 1;
    final gridYs = [plot.bottom, plot.top + plot.height / 2, plot.top];
    for (var i = 0; i < 3; i++) {
      canvas.drawLine(
        Offset(plot.left, gridYs[i]),
        Offset(plot.right, gridYs[i]),
        line,
      );
      final text = style.measure(g.valueLabels[i]);
      text.paint(
        canvas,
        Offset(plot.left - Spacing.s - text.width, gridYs[i] - text.height / 2),
      );
      text.dispose();
    }
    final rects = barRects(plot.size, values, g.max);
    const radius = Radius.circular(Radii.field / 3);
    for (var i = 0; i < rects.length; i++) {
      if (rects[i].height <= 0) continue;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          rects[i].shift(plot.topLeft),
          topLeft: radius,
          topRight: radius,
        ),
        Paint()..color = i == selected ? style.barSelected : style.bar,
      );
    }
    final slot = g.slotWidth(values.length);
    for (var i = 0; i < values.length; i++) {
      if ((values.length - 1 - i) % g.stride != 0) continue;
      final text = style.measure(axisLabels[i]);
      final center = plot.left + (i + 0.5) * slot;
      final x = (center - text.width / 2)
          .clamp(0.0, math.max(0.0, size.width - text.width))
          .toDouble();
      text.paint(canvas, Offset(x, plot.bottom + Spacing.xs));
      text.dispose();
    }
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final slot = geometry.slotWidth(values.length);
    return [
      for (var i = 0; i < values.length; i++)
        CustomPainterSemantics(
          key: ValueKey<int>(i),
          rect: Rect.fromLTWH(
            geometry.plot.left + i * slot,
            0,
            slot,
            size.height,
          ),
          properties: SemanticsProperties(
            label: semanticLabels[i],
            selected: i == selected,
            button: true,
            textDirection: TextDirection.ltr,
            onTap: () => onSelect(i),
          ),
        ),
    ];
  };

  @override
  bool shouldRepaint(_BarPainter old) => true;

  @override
  bool shouldRebuildSemantics(_BarPainter old) => true;
}
