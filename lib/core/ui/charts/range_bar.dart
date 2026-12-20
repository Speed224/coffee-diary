import 'package:material_ui/material_ui.dart';

import 'chart_style.dart';

/// Positions of a [RangeBar]'s parts as fractions (0-1) of its own width.
typedef RangeFractions = ({double boxStart, double boxEnd, double median});

/// Where the middle-half box and the median tick sit on a track that spans
/// [min] to [max]. A single value (`min == max`) gives a full box and a
/// centered tick.
RangeFractions rangeFractions({
  required int min,
  required int p25,
  required int median,
  required int p75,
  required int max,
}) {
  if (max <= min) return (boxStart: 0, boxEnd: 1, median: 0.5);
  final span = (max - min).toDouble();
  double at(int v) => ((v - min) / span).clamp(0.0, 1.0);
  return (boxStart: at(p25), boxEnd: at(p75), median: at(median));
}

/// A small bar showing the spread of a method's brew times: the whole range
/// (min to max) as a track, the middle half (p25 to p75) as a box and the
/// median as a tick. The scale is the bar's own range, so rows of different
/// methods are not comparable by design. Decorative: the row text carries the
/// numbers. Never mirrored (small on the left).
class RangeBar extends StatelessWidget {
  /// Creates a bar; values are in the same unit (milliseconds).
  const RangeBar({
    required this.min,
    required this.p25,
    required this.median,
    required this.p75,
    required this.max,
    this.height = 12,
    super.key,
  });

  /// Smallest value.
  final int min;

  /// First quartile.
  final int p25;

  /// Median.
  final int median;

  /// Third quartile.
  final int p75;

  /// Largest value.
  final int max;

  /// Bar height in dp.
  final double height;

  @override
  Widget build(BuildContext context) {
    final style = ChartStyle.of(context);
    final f = rangeFractions(
      min: min,
      p25: p25,
      median: median,
      p75: p75,
      max: max,
    );
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _RangePainter(style, f)),
      ),
    );
  }
}

class _RangePainter extends CustomPainter {
  _RangePainter(this.style, this.f);

  final ChartStyle style;
  final RangeFractions f;

  static const double _tickWidth = 2;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    final track = RRect.fromRectAndRadius(Offset.zero & size, radius);
    canvas.drawRRect(track, Paint()..color = style.track);
    canvas.save();
    canvas.clipRRect(track);
    canvas.drawRect(
      Rect.fromLTRB(
        f.boxStart * size.width,
        0,
        f.boxEnd * size.width,
        size.height,
      ),
      Paint()..color = style.bar,
    );
    canvas.restore();
    final x = (f.median * size.width).clamp(
      _tickWidth / 2,
      size.width - _tickWidth / 2,
    );
    canvas.drawRect(
      Rect.fromLTWH(x - _tickWidth / 2, 0, _tickWidth, size.height),
      Paint()..color = style.tick,
    );
  }

  @override
  bool shouldRepaint(_RangePainter old) => old.style != style || old.f != f;
}
