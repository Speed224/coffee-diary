import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brew_timing.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/durations.dart';

/// Gap between two segments of the strip, in dp.
const double timelineGap = 2;

/// Width of the now cursor, in dp.
const double timelineCursorWidth = 2;

/// How far the now cursor rises above and sinks below the strip, in dp.
const double timelineCursorOverhang = 3;

/// Space kept between two labels above the strip, in dp.
const double timelineLabelGap = 4;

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

/// Where [ms] falls on a strip drawn with [rects] for [segments] (see
/// [timelineRects]): inside the segment that holds it, at the end of the
/// last one when past them all, 0 with none.
double timelineX(
  List<TimingSegment> segments,
  List<({double left, double width})> rects,
  int ms,
) {
  if (segments.isEmpty || rects.length != segments.length) return 0;
  for (var i = 0; i < segments.length; i++) {
    final s = segments[i];
    if (ms < s.startMs) return rects[i].left;
    if (ms <= s.endMs) {
      final span = s.endMs - s.startMs;
      final f = span <= 0 ? 0.0 : (ms - s.startMs) / span;
      return rects[i].left + rects[i].width * f;
    }
  }
  return rects.last.left + rects.last.width;
}

/// Which of the labels above the strip are drawn (R19): `(left, right)` extents
/// in dp of each wanted label, with its `distance` from now (smaller = nearer;
/// 0 for the segment that holds now). A label that would overlap the last one
/// kept is dropped, unless it is nearer now: then the kept one goes instead.
/// Returns the indices kept, in order.
List<int> timelineLabelSlots(
  List<({double left, double right, double distance})> labels,
) {
  final kept = <int>[];
  for (var i = 0; i < labels.length; i++) {
    final l = labels[i];
    var drop = false;
    while (kept.isNotEmpty) {
      final last = labels[kept.last];
      if (last.right + timelineLabelGap <= l.left) break;
      if (l.distance < last.distance) {
        kept.removeLast();
      } else {
        drop = true;
        break;
      }
    }
    if (!drop) kept.add(i);
  }
  return kept;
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
///
/// The guided view (ADR-0049) passes [nowMs]: it becomes a pour timeline
/// (R19): finished segments `tertiary`, the one holding now `tertiary` at
/// half, the ones to come `outline` faded, gaps and the tail
/// `outlineVariant`, and an ink cursor ([timelineCursorWidth] wide, rising
/// [timelineCursorOverhang] above and below). [labelOf] puts a short text
/// (the grams of a pour) above its segment, see [timelineLabelSlots].
/// [semanticsLabel] replaces the segment list.
class BrewTimeline extends StatelessWidget {
  /// Creates the timeline for [segments] (see `timingSegments`).
  const BrewTimeline({
    required this.segments,
    required this.bloomOpen,
    this.captionVisible = true,
    this.stripHeight = 6,
    this.nowMs,
    this.labelOf,
    this.semanticsLabel,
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

  /// The instant a cursor marks; segments after it are faded. None when null.
  final int? nowMs;

  /// The text above a segment (null = none); the row of labels is only
  /// added when this is set.
  final String? Function(TimingSegment s)? labelOf;

  /// Replaces the screen reader label (the segment list) when set.
  final String? semanticsLabel;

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
    final now = nowMs;
    Color colorOf(TimingSegment s) {
      if (s.kind == SegmentKind.gap ||
          s.kind == SegmentKind.end ||
          s.kind == SegmentKind.now) {
        return scheme.outlineVariant;
      }
      if (now != null) {
        if (s.endMs <= now) return scheme.tertiary;
        if (s.startMs <= now) return scheme.tertiary.withValues(alpha: 0.5);
        return scheme.outline.withValues(alpha: 0.35);
      }
      return switch (s.kind) {
        SegmentKind.bloomPour => scheme.tertiary,
        SegmentKind.bloom => scheme.tertiary.withValues(alpha: 0.5),
        _ => (s.pour.isOdd ? scheme.secondary : scheme.outline).withValues(
          alpha: s.unknownEnd ? 0.5 : 1,
        ),
      };
    }

    final strip = SizedBox(
      height: stripHeight,
      width: double.infinity,
      child: CustomPaint(
        painter: TimelinePainter(
          segments,
          [for (final s in segments) colorOf(s)],
          nowMs: now,
          cursorColor: scheme.onSurface,
        ),
      ),
    );
    final labels = labelOf;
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
      label:
          semanticsLabel ??
          [for (final s in segments) partLabel(l10n, s)].join(', '),
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (labels != null)
              _TimelineLabels(segments: segments, nowMs: now, labelOf: labels),
            // With labels the cursor's overhang gets its room inside the box;
            // without them the height stays the strip's (painted outside).
            if (now != null && labels != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: timelineCursorOverhang,
                ),
                child: strip,
              )
            else
              strip,
            ?caption,
          ],
        ),
      ),
    );
  }
}

/// Paints the strip: one stadium per segment in the matching color.
/// Public so tests can read the segments and colors it was given.
class TimelinePainter extends CustomPainter {
  /// Creates the painter; [colors] has one entry per segment.
  TimelinePainter(this.segments, this.colors, {this.nowMs, this.cursorColor});

  /// Segments drawn, in time order.
  final List<TimingSegment> segments;

  /// Fill of each segment.
  final List<Color> colors;

  /// The instant a thin cursor marks; none when null.
  final int? nowMs;

  /// Colour of the cursor; none is drawn without one.
  final Color? cursorColor;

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
    final now = nowMs;
    final cursor = cursorColor;
    if (now != null && cursor != null && rects.isNotEmpty) {
      final x = timelineX(segments, rects, now);
      canvas.drawRRect(
        RRect.fromLTRBR(
          x - timelineCursorWidth / 2,
          -timelineCursorOverhang,
          x + timelineCursorWidth / 2,
          size.height + timelineCursorOverhang,
          const Radius.circular(timelineCursorWidth / 2),
        ),
        Paint()..color = cursor,
      );
    }
  }

  // Rebuilt at most once a second, and the strip is a few rectangles.
  @override
  bool shouldRepaint(TimelinePainter old) => true;
}

/// The row of labels above the strip: each centred on its segment, clamped
/// to the strip, thinned by [timelineLabelSlots]. One text line high.
class _TimelineLabels extends StatelessWidget {
  const _TimelineLabels({
    required this.segments,
    required this.nowMs,
    required this.labelOf,
  });

  final List<TimingSegment> segments;
  final int? nowMs;
  final String? Function(TimingSegment s) labelOf;

  int _distance(TimingSegment s) {
    final now = nowMs;
    if (now == null || (now >= s.startMs && now <= s.endMs)) return 0;
    return now < s.startMs ? s.startMs - now : now - s.endMs;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final base = theme.textTheme.labelSmall?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    TextPainter measure(String text, TextStyle? style) => TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final line = measure('0', base);
    final height = line.height;
    line.dispose();
    return SizedBox(
      height: height,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final rects = timelineRects(segments, width);
          final wanted = <({int index, String text, double w})>[];
          for (var i = 0; i < segments.length && i < rects.length; i++) {
            final text = labelOf(segments[i]);
            if (text == null || text.isEmpty) continue;
            final p = measure(text, base);
            wanted.add((index: i, text: text, w: p.width));
            p.dispose();
          }
          double leftOf(int i, double w) =>
              (rects[i].left + (rects[i].width - w) / 2).clamp(
                0.0,
                (width - w).clamp(0.0, double.infinity),
              );
          final kept = timelineLabelSlots([
            for (final w in wanted)
              (
                left: leftOf(w.index, w.w),
                right: leftOf(w.index, w.w) + w.w,
                distance: _distance(segments[w.index]).toDouble(),
              ),
          ]);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (final k in kept)
                Positioned(
                  left: leftOf(wanted[k].index, wanted[k].w),
                  top: 0,
                  child: Text(
                    wanted[k].text,
                    maxLines: 1,
                    softWrap: false,
                    style: base?.copyWith(
                      color:
                          _distance(segments[wanted[k].index]) == 0 &&
                              nowMs != null
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
