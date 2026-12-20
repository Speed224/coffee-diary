import 'guided_plan.dart';
import 'recipe_plan.dart';

// The voice coach's timeline (ADR-0062, spec r23): what the voice says and
// when, as a pure function of the plan's step kinds and times. No method
// name appears here: immersion plans get the same rules as pour-overs.

/// Shortest gap between two cue points that gets a wait phrase and a
/// countdown (VW5).
const Duration minSpokenWait = Duration(seconds: 6);

/// A cue this late keeps its instructions but loses its wait and count (VW9).
const Duration staleCue = Duration(seconds: 1);

/// One planned voice cue of a guided plan, at its unshifted time (ADR-0062).
class GuideCue {
  /// Instructions and/or a wait.
  const GuideCue.say(
    this.atMs,
    this.steps, {
    this.waitUntilMs,
    this.drawdown = false,
  }) : count = null;

  /// One countdown number (3, 2, 1).
  const GuideCue.count(this.atMs, int this.count)
    : steps = const [],
      waitUntilMs = null,
      drawdown = false;

  /// Planned (unshifted) time of the cue.
  final int atMs;

  /// Steps said first, joined.
  final List<RecipeStep> steps;

  /// Planned start of the next step: "Wait <time left>".
  final int? waitUntilMs;

  /// "Wait for the drawdown to finish".
  final bool drawdown;

  /// The countdown number, for a count cue.
  final int? count;

  @override
  bool operator ==(Object other) =>
      other is GuideCue &&
      other.atMs == atMs &&
      other.waitUntilMs == waitUntilMs &&
      other.drawdown == drawdown &&
      other.count == count &&
      other.steps.length == steps.length &&
      [for (var i = 0; i < steps.length; i++) steps[i] == other.steps[i]]
          .every((e) => e);

  @override
  int get hashCode =>
      Object.hash(atMs, waitUntilMs, drawdown, count, Object.hashAll(steps));

  @override
  String toString() {
    final c = count;
    if (c != null) return '${_clock(atMs)} count $c';
    final names = steps.map((s) => s.kind.name).join(',');
    final w = waitUntilMs;
    return '${_clock(atMs)} say[$names]'
        '${w != null ? ' wait→${_clock(w)}' : ''}'
        '${drawdown ? ' drawdown' : ''}';
  }
}

String _clock(int ms) {
  final s = ms ~/ 1000;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// The cues of [g] in time order (spec r23 §1). Unshifted; build once per
/// plan: the shift moves every pending cue alike.
List<GuideCue> guideCues(
  GuidedPlan g, {
  Duration lead = stepLead,
  Duration minWait = minSpokenWait,
}) {
  final leadMs = lead.inMilliseconds;
  final minMs = minWait.inMilliseconds;
  // By start; equal starts keep the plan's order.
  final indexed = [...g.plan.steps.indexed]
    ..sort((a, b) {
      final t = (a.$2.startMs ?? 0).compareTo(b.$2.startMs ?? 0);
      return t != 0 ? t : a.$1.compareTo(b.$1);
    });
  final steps = [for (final (_, s) in indexed) s];

  // Groups: a step at most [lead] after the previous one joins it.
  final groups = <({int at, List<RecipeStep> steps})>[];
  int? prev;
  for (final s in steps) {
    final at = s.startMs ?? 0;
    if (prev != null && at - prev <= leadMs) {
      groups.last.steps.add(s);
    } else {
      groups.add((at: at, steps: [s]));
    }
    prev = at;
  }
  final groupAt = {for (final gr in groups) gr.at: gr};

  // Points: group times, water ends, and Start when no group is there.
  final points = <int>{
    for (final gr in groups) gr.at,
    for (final s in steps)
      if (s.kind.isWater && s.endMs != null) s.endMs!,
    if (!groupAt.containsKey(0)) 0,
  }.toList()..sort();

  bool isEnd(List<RecipeStep> l) =>
      l.any((s) => s.kind == RecipeStepKind.drawdownEnd);
  bool open(int p) => steps.any(
    (s) =>
        s.kind.isWater &&
        s.endMs != null &&
        (s.startMs ?? 0) <= p &&
        p < s.endMs!,
  );

  final cues = <GuideCue>[];
  for (var i = 0; i < points.length; i++) {
    final p = points[i];
    final gr = groupAt[p];
    final q = i + 1 < points.length ? points[i + 1] : null;
    final qGroup = q == null ? null : groupAt[q];

    final canWait = qGroup != null && !open(p) && q! - p >= minMs;
    final say = gr?.steps ?? const <RecipeStep>[];
    if (say.isNotEmpty || canWait) {
      final toEnd = canWait && isEnd(qGroup.steps);
      cues.add(
        GuideCue.say(
          p,
          say,
          waitUntilMs: canWait && !toEnd ? q : null,
          drawdown: toEnd,
        ),
      );
    }
    // Countdown before every non-end group that is not at 0.
    if (gr != null && p > 0 && !isEnd(gr.steps) && i > 0) {
      if (p - points[i - 1] >= minMs) {
        for (var k = lead.inSeconds; k >= 1; k--) {
          cues.add(GuideCue.count(p - k * 1000, k));
        }
      }
    }
  }
  final order = [...cues.indexed]
    ..sort((a, b) {
      final t = a.$2.atMs.compareTo(b.$2.atMs);
      return t != 0 ? t : a.$1.compareTo(b.$1);
    });
  return [for (final (_, c) in order) c];
}

/// What one utterance says. `waitMs` is the time left; a count is alone.
typedef GuideSpeech = ({
  List<RecipeStep> steps,
  int? waitMs,
  bool drawdown,
  int? count,
});

/// The cues due at [elapsedMs]: those from index [said] whose
/// `atMs + shiftMs <= elapsedMs`.
///
/// Returns what to say (null: nothing), the new [said], and when the next cue
/// is due (shifted ms, null: none). Every due say cue gives its steps (a
/// catch-up reads them all); only the last due cue may add a wait or a count,
/// and only when it is less than [staleCue] late. Pure: the caller keeps
/// [said].
({GuideSpeech? speech, int said, int? nextAtMs}) guideSpeechAt(
  List<GuideCue> cues, {
  required int elapsedMs,
  required int shiftMs,
  required int said,
}) {
  var n = said;
  final steps = <RecipeStep>[];
  GuideCue? last;
  while (n < cues.length && cues[n].atMs + shiftMs <= elapsedMs) {
    last = cues[n];
    steps.addAll(last.steps);
    n++;
  }
  int? waitMs;
  var drawdown = false;
  int? count;
  if (last != null &&
      elapsedMs - (last.atMs + shiftMs) < staleCue.inMilliseconds) {
    final w = last.waitUntilMs;
    if (w != null) {
      final left = w + shiftMs - elapsedMs;
      if (left > 0) waitMs = left;
    }
    drawdown = last.drawdown;
    if (steps.isEmpty) count = last.count;
  }
  final speaks =
      steps.isNotEmpty || waitMs != null || drawdown || count != null;
  return (
    speech: speaks
        ? (steps: steps, waitMs: waitMs, drawdown: drawdown, count: count)
        : null,
    said: n,
    nextAtMs: n < cues.length ? cues[n].atMs + shiftMs : null,
  );
}
