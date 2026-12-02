import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brew_timing.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/durations.dart';

/// Gap between two segments of the strip, in dp.
const double timelineGap = 2;

/// Narrowest a segment is drawn, in dp, so a short pour stays visible.
const double timelineMinSegment = 3;

/// Horizontal extents `(left, width)` of [segments] in a strip [width] dp wide.
///
/// Widths are proportional to the durations after the gaps are taken out, but
/// never below [timelineMinSegment]; the space a short segment borrows comes
/// off the longer ones. With no duration at all the segments share equally.
List<({double left, double width})> timelineRects(
  List<TimingSegment> segments,
  double width,
) {
  final n = segments.length;
  if (n == 0 || width <= 0) return const [];
  final room = (width - timelineGap * (n - 1)).clamp(0.0, double.infinity);
  final minimum = (room / n).clamp(0.0, timelineMinSegment);
  final weights = [
    for (final s in segments)
      (s.endMs - s.startMs).clamp(0, 1 << 40).toDouble(),
  ];
  final widths = List<double>.filled(n, 0);
  final pinned = List<bool>.filled(n, false);
  // A segment pinned at the minimum frees weight for the others, which can pin
  // more of them: repeat until stable (at most n rounds).
  for (var round = 0; round <= n; round++) {
    var free = room;
    var freeWeight = 0.0;
    for (var i = 0; i < n; i++) {
      if (pinned[i]) {
        free -= minimum;
      } else {
        freeWeight += weights[i];
      }
    }
    var changed = false;
    for (var i = 0; i < n; i++) {
      if (pinned[i]) {
        widths[i] = minimum;
        continue;
      }
      final share = freeWeight > 0
          ? free * weights[i] / freeWeight
          : free / pinned.where((p) => !p).length;
      widths[i] = share;
      if (share < minimum) {
        pinned[i] = true;
        changed = true;
      }
    }
    if (!changed) break;
  }
  final out = <({double left, double width})>[];
  var left = 0.0;
  for (final w in widths) {
    out.add((left: left, width: w));
    left += w + timelineGap;
  }
  return out;
}

/// The brew so far as a thin strip of segments plus a short caption.
///
/// The strip has one stadium per [TimingSegment], widths proportional to the
/// durations: the bloom water `tertiary`, the rest of the bloom `tertiary` at
/// half strength, pours alternating `secondary` and `outline` (half strength
/// when the end is unknown), gaps and the tail (drawdown, end or now)
/// `outlineVariant`. The caption shows the last two closed segments (gaps
/// left out) and the tail as splits (`Blooming +0:35 · Pour 2 +0:20 ·
/// Total 2:20 (+0:40)`), one line that scales down. Semantics: one label
/// with every segment, gaps included.
class BrewTimeline extends StatelessWidget {
  /// Creates the timeline for [segments] (see `timingSegments`).
  const BrewTimeline({
    required this.segments,
    required this.bloomOpen,
    this.captionVisible = true,
    this.stripHeight = 6,
    super.key,
  });

  /// Segments in time order.
  final List<TimingSegment> segments;

  /// Whether the bloom is still running: the caption is green.
  final bool bloomOpen;

  /// Whether to show the caption under the strip (false for the compact bar).
  final bool captionVisible;

  /// Height of the strip in dp.
  final double stripHeight;

  static String _time(int ms) =>
      formatBrewDuration(Duration(milliseconds: ms < 0 ? 0 : ms));

  /// Caption text of one segment, e.g. `Pour 2 +0:30`.
  static String partLabel(AppLocalizations l10n, TimingSegment s) {
    final split = l10n.brewSplit(_time(s.endMs - s.startMs));
    return switch (s.kind) {
      SegmentKind.bloomPour => l10n.brewBloomPourAt(split),
      // The bloom counts from the start, its water included.
      SegmentKind.bloom => l10n.brewBloomAt(l10n.brewSplit(_time(s.endMs))),
      SegmentKind.pour when s.unknownEnd => l10n.brewPourAt(
        s.pour,
        _time(s.startMs),
      ),
      SegmentKind.pour => l10n.brewPourAt(s.pour, split),
      SegmentKind.gap => l10n.brewGapAt(split),
      SegmentKind.end when s.endMs == s.startMs => l10n.brewTotalAt(
        _time(s.endMs),
      ),
      SegmentKind.end => l10n.brewSplitEnd(
        _time(s.endMs),
        _time(s.endMs - s.startMs),
      ),
      SegmentKind.now => l10n.brewSplitNow(_time(s.endMs - s.startMs)),
    };
  }

  /// The caption parts: the last two closed segments (no gaps), then the
  /// tail.
  List<String> captionParts(AppLocalizations l10n) {
    final hasTail =
        segments.isNotEmpty &&
        (segments.last.kind == SegmentKind.end ||
            segments.last.kind == SegmentKind.now);
    final closed = [
      for (final s
          in hasTail ? segments.sublist(0, segments.length - 1) : segments)
        if (s.kind != SegmentKind.gap) s,
    ];
    final shown = [
      ...closed.skip(closed.length > 2 ? closed.length - 2 : 0),
      if (hasTail) segments.last,
    ];
    return [for (final s in shown) partLabel(l10n, s)];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    Color colorOf(TimingSegment s) => switch (s.kind) {
      SegmentKind.bloomPour => scheme.tertiary,
      SegmentKind.bloom => scheme.tertiary.withValues(alpha: 0.5),
      SegmentKind.pour =>
        (s.pour.isOdd ? scheme.secondary : scheme.outline).withValues(
          alpha: s.unknownEnd ? 0.5 : 1,
        ),
      SegmentKind.gap ||
      SegmentKind.end ||
      SegmentKind.now => scheme.outlineVariant,
    };

    final strip = SizedBox(
      height: stripHeight,
      width: double.infinity,
      child: CustomPaint(
        painter: TimelinePainter(segments, [
          for (final s in segments) colorOf(s),
        ]),
      ),
    );
    final parts = captionParts(l10n);
    final caption = captionVisible && parts.isNotEmpty
        ? Padding(
            padding: const EdgeInsets.only(top: Spacing.xs),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                parts.join(' · '),
                maxLines: 1,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: bloomOpen ? scheme.tertiary : scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          )
        : null;
    return Semantics(
      container: true,
      label: [for (final s in segments) partLabel(l10n, s)].join(', '),
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [strip, ?caption],
        ),
      ),
    );
  }
}

/// Paints the strip: one stadium per segment in the matching color.
/// Public so tests can read the segments and colors it was given.
class TimelinePainter extends CustomPainter {
  /// Creates the painter; [colors] has one entry per segment.
  TimelinePainter(this.segments, this.colors);

  /// Segments drawn, in time order.
  final List<TimingSegment> segments;

  /// Fill of each segment.
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rects = timelineRects(segments, size.width);
    final radius = Radius.circular(size.height / 2);
    for (var i = 0; i < rects.length; i++) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          rects[i].left,
          0,
          rects[i].left + rects[i].width,
          size.height,
          radius,
        ),
        Paint()..color = colors[i],
      );
    }
  }

  // Rebuilt at most once a second, and the strip is a few rectangles.
  @override
  bool shouldRepaint(TimelinePainter old) => true;
}
