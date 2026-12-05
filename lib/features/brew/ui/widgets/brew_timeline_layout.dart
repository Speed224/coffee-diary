import '../../../../core/brew/brew_timing.dart';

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
