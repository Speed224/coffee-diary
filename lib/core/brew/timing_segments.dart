part of 'brew_timing.dart';

/// What a [TimingSegment] shows.
enum SegmentKind {
  /// The bloom water, from the start.
  bloomPour,

  /// The bloom after its water (the whole bloom when that end is unknown).
  bloom,

  /// A pour.
  pour,

  /// Between two pours (or the bloom and the first pour).
  gap,

  /// After the last mark of a finished brew, to the total (the drawdown
  /// after a pour).
  end,

  /// After the last mark of a running timer, to now.
  now,
}

/// One interval of a brew's timeline. [pour] is the 1-based pour number for
/// [SegmentKind.pour], else 0. [unknownEnd] marks a pour whose end was not
/// recorded (before schema v13): it is drawn up to the next mark.
typedef TimingSegment = ({
  SegmentKind kind,
  int pour,
  int startMs,
  int endMs,
  bool unknownEnd,
});

/// The segments of [t] in time order: bloom pour and bloom, each pour with
/// the gaps between, then the tail to the total ([SegmentKind.end]) or, for
/// a running timer ([nowMs] given, no total), to now ([SegmentKind.now]).
///
/// While running, [bloomOpen] says the bloom has not ended: the open bloom
/// part runs to now and nothing follows. A pour without an end is open to
/// now when it is the last of a running timer; otherwise its end is unknown
/// and it runs to the next start (or the tail).
///
/// Tolerant, never throws (forms pass half-typed values): skips pours out of
/// order or outside the total (or past [nowMs]) and empty segments. A
/// finished brew always ends with an [SegmentKind.end] segment, empty when
/// the last pour's end is unknown.
List<TimingSegment> timingSegments(
  BrewTiming t, {
  int? nowMs,
  bool bloomOpen = false,
}) {
  final total = t.totalMs;
  final running = total == null && nowMs != null;
  final limit = total ?? nowMs;
  int clamp(int ms) => limit == null ? ms : math.min(ms, limit);
  final segments = <TimingSegment>[];
  var number = 0;
  void add(
    SegmentKind kind,
    int start,
    int end, {
    bool pour = false,
    bool unknown = false,
  }) {
    if (end <= start) return;
    segments.add((
      kind: kind,
      pour: pour ? ++number : 0,
      startMs: start,
      endMs: end,
      unknownEnd: unknown,
    ));
  }

  final bloomPour = t.bloomPourEndMs;
  final bloom = t.bloomEndMs;
  var cursor = 0;
  if (running && bloomOpen) {
    if (bloomPour != null && bloomPour > 0 && bloomPour < nowMs) {
      add(SegmentKind.bloomPour, 0, bloomPour);
      add(SegmentKind.bloom, bloomPour, nowMs);
    } else {
      add(SegmentKind.bloomPour, 0, nowMs);
    }
    return segments;
  }
  if (bloom != null && bloom > 0) {
    final end = clamp(bloom);
    if (bloomPour != null && bloomPour > 0 && bloomPour <= bloom) {
      add(SegmentKind.bloomPour, 0, clamp(bloomPour));
      add(SegmentKind.bloom, clamp(bloomPour), end);
    } else {
      add(SegmentKind.bloom, 0, end);
    }
    cursor = end;
  }
  final pours = [...t.pours]..sort((a, b) => a.startMs.compareTo(b.startMs));
  for (var i = 0; i < pours.length; i++) {
    final p = pours[i];
    final inside =
        limit == null || (running ? p.startMs <= limit : p.startMs < limit);
    if (p.startMs < cursor || !inside) continue;
    add(SegmentKind.gap, cursor, p.startMs);
    final next = i + 1 < pours.length ? pours[i + 1].startMs : null;
    final end = p.endMs;
    if (end != null) {
      add(SegmentKind.pour, p.startMs, clamp(end), pour: true);
      cursor = math.max(cursor, clamp(end));
    } else if (running && next == null) {
      add(SegmentKind.pour, p.startMs, nowMs, pour: true);
      cursor = math.max(cursor, nowMs);
    } else {
      final to = clamp(next ?? limit ?? p.startMs);
      add(SegmentKind.pour, p.startMs, to, pour: true, unknown: true);
      cursor = math.max(cursor, to);
    }
  }
  if (total != null) {
    if (total >= cursor) {
      segments.add((
        kind: SegmentKind.end,
        pour: 0,
        startMs: cursor,
        endMs: total,
        unknownEnd: false,
      ));
    }
  } else if (running) {
    add(SegmentKind.now, cursor, nowMs);
  }
  return segments;
}
