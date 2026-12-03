import 'dart:math' as math;

import 'guided_plan.dart';
import 'recipe_plan.dart';

// What the guided view shows at one instant (ADR-0049, spec r12 §4.1): a pure
// function of the plan, the elapsed time, the shift and the events fired.

/// What the guide is doing.
enum GuidePhase {
  /// Pouring the Blooming water.
  bloomWater,

  /// The Blooming rests.
  bloomRest,

  /// A pour.
  pour,

  /// A gap, or before the first step.
  wait,

  /// After the last water step, before the planned end.
  drawdown,

  /// After the last event.
  over,
}

/// The step that follows the current phase: [atMs] is its shifted start,
/// [pour] its number for a pour, [waitsBefore] whether it starts later than
/// the current phase ends.
typedef GuideNext = ({RecipeStep step, int atMs, int? pour, bool waitsBefore});

/// A step already done: [pour] is its number for a pour.
typedef GuideDone = ({RecipeStep step, int? pour});

/// What the guided view shows at one instant (immutable).
class GuideProgress {
  /// Creates the value.
  const GuideProgress({
    required this.phase,
    required this.untilMs,
    required this.progress,
    required this.pourCount,
    this.step,
    this.pourNumber,
    this.stepGrams,
    this.pouredEstimate,
    this.runningTotal,
    this.planTotal,
    this.action,
    this.done = const [],
    this.upcoming = const [],
    this.overMs = 0,
  });

  /// The phase.
  final GuidePhase phase;

  /// The current step (Blooming or the pour); null in a gap or drawdown.
  final RecipeStep? step;

  /// The number of the pour in progress (1-based).
  final int? pourNumber;

  /// How many pours the plan has.
  final int pourCount;

  /// When the phase ends (shifted), in ms.
  final int untilMs;

  /// 0-1 along the phase.
  final double progress;

  /// The grams of the water step in progress.
  final double? stepGrams;

  /// The water that should be in by now from the current step, linear over
  /// its window; null outside a water phase or without grams.
  final double? pouredEstimate;

  /// The planned water so far: ended water steps plus [pouredEstimate].
  final double? runningTotal;

  /// The recipe's planned water; null hides the total line.
  final double? planTotal;

  /// The action or note that fired less than [guideActionMs] ago.
  final RecipeStep? action;

  /// The steps done before this phase, the most recent first (not the
  /// current step, not the action in the now card).
  final List<GuideDone> done;

  /// The last step done; null at the start.
  GuideDone? get previous => done.firstOrNull;

  /// The steps after this phase in order; empty when nothing is left. Each
  /// [GuideNext.waitsBefore] compares its start with the end of the step
  /// before it.
  final List<GuideNext> upcoming;

  /// The step after this phase; null when nothing is left.
  GuideNext? get next => upcoming.firstOrNull;

  /// Time past the planned end ([GuidePhase.over]).
  final int overMs;
}

/// How long a fired action or note stays in the now card.
const int guideActionMs = 5000;

/// What to show at [elapsedMs] for a run with [shiftMs] and [fired] events
/// done. Pending times are the planned ones plus [shiftMs].
GuideProgress guideProgress(
  GuidedPlan g, {
  required int elapsedMs,
  required int shiftMs,
  required int fired,
}) {
  final events = g.events;
  final steps = g.plan.steps;
  fired = fired.clamp(0, events.length);
  final bloomIndex = steps.indexWhere((s) => s.kind == RecipeStepKind.bloom);
  var bloomWaterOpen = g.startsWithBloom;
  var bloomOpen = g.startsWithBloom;
  int? openPour = g.startsWithPour
      ? steps.indexWhere((s) => s.kind == RecipeStepKind.pour)
      : null;
  var done = 0.0;
  var anyWater = false;
  for (var i = 0; i < fired; i++) {
    final e = events[i];
    switch (e.kind) {
      case GuideEventKind.bloomPourEnd:
        bloomWaterOpen = false;
        done += steps[e.step].grams ?? 0;
        anyWater = true;
      case GuideEventKind.pourStart:
        bloomOpen = false;
        openPour = e.step;
      case GuideEventKind.pourEnd:
        openPour = null;
        bloomOpen = false;
        done += steps[e.step].grams ?? 0;
        anyWater = true;
      case GuideEventKind.action || GuideEventKind.end:
        break;
    }
  }
  int at(int i) => events[i].atMs + shiftMs;
  final pending = [for (var i = fired; i < events.length; i++) i];
  final pourNumbers = <int, int>{};
  for (final (i, s) in steps.indexed) {
    if (s.kind == RecipeStepKind.pour) pourNumbers[i] = pourNumbers.length + 1;
  }
  final pourStarts = pending.where(
    (i) => events[i].kind == GuideEventKind.pourStart,
  );

  GuidePhase phase;
  RecipeStep? step;
  int? number;
  int until;
  int startMs;
  if (fired >= events.length) {
    phase = GuidePhase.over;
    until = g.endMs + shiftMs;
    startMs = until;
  } else if (bloomWaterOpen) {
    phase = GuidePhase.bloomWater;
    step = steps[bloomIndex];
    until = at(
      pending.firstWhere((i) => events[i].kind == GuideEventKind.bloomPourEnd),
    );
    startMs = 0;
  } else if (openPour != null) {
    phase = GuidePhase.pour;
    step = steps[openPour];
    number = pourNumbers[openPour];
    until = at(
      pending.firstWhere(
        (i) =>
            events[i].kind == GuideEventKind.pourEnd &&
            events[i].step == openPour,
      ),
    );
    startMs = (step.startMs ?? 0) + shiftMs;
  } else if (bloomOpen) {
    phase = GuidePhase.bloomRest;
    step = steps[bloomIndex];
    until = pourStarts.isEmpty ? g.endMs + shiftMs : at(pourStarts.first);
    startMs = (step.endMs ?? 0) + shiftMs;
  } else {
    final previous = fired == 0 ? 0 : events[fired - 1].atMs + shiftMs;
    if (pourStarts.isEmpty && anyWater) {
      phase = GuidePhase.drawdown;
      until = g.endMs + shiftMs;
    } else {
      phase = GuidePhase.wait;
      until = at(fired);
    }
    startMs = previous;
  }

  final span = until - startMs;
  final progress = phase == GuidePhase.over
      ? 1.0
      : span <= 0
      ? 1.0
      : ((elapsedMs - startMs) / span).clamp(0.0, 1.0);
  final water = phase == GuidePhase.bloomWater || phase == GuidePhase.pour;
  final grams = water ? step?.grams : null;
  final estimate = grams == null ? null : grams * progress;
  final planTotal = g.plan.total;
  final running = planTotal == null
      ? null
      : phase == GuidePhase.over
      ? planTotal
      : done + (estimate ?? 0);

  // The action or note that just fired and is still showing.
  RecipeStep? action;
  if (fired > 0) {
    final last = events[fired - 1].atMs;
    for (var i = fired - 1; i >= 0 && events[i].atMs == last; i--) {
      if (events[i].kind != GuideEventKind.action) continue;
      final shown = elapsedMs - (last + shiftMs) < guideActionMs;
      if (shown && (pending.isEmpty || at(pending.first) > elapsedMs)) {
        action = steps[events[i].step];
      }
      break;
    }
  }

  final upcoming = <GuideNext>[];
  if (phase != GuidePhase.over) {
    var previousEnd = until;
    for (final i in pending) {
      final k = events[i].kind;
      if (k == GuideEventKind.pourEnd || k == GuideEventKind.bloomPourEnd) {
        continue;
      }
      final index = events[i].step;
      upcoming.add((
        step: steps[index],
        atMs: at(i),
        pour: pourNumbers[index],
        waitsBefore: at(i) > previousEnd,
      ));
      final close = pending.where(
        (j) =>
            events[j].kind == GuideEventKind.pourEnd && events[j].step == index,
      );
      previousEnd = math.max(
        previousEnd,
        close.isEmpty ? at(i) : at(close.first),
      );
    }
  }

  // The finished steps that are not the one in the now card, newest first.
  final finished = <GuideDone>[];
  for (var i = fired - 1; i >= 0; i--) {
    final e = events[i];
    final isDone =
        e.kind == GuideEventKind.pourEnd ||
        e.kind == GuideEventKind.bloomPourEnd ||
        e.kind == GuideEventKind.action;
    final shown = identical(steps[e.step], step) || steps[e.step] == action;
    if (isDone && !shown) {
      finished.add((step: steps[e.step], pour: pourNumbers[e.step]));
    }
  }

  return GuideProgress(
    phase: phase,
    step: step,
    pourNumber: number,
    pourCount: g.pourCount,
    untilMs: until,
    progress: progress,
    stepGrams: grams,
    pouredEstimate: estimate,
    runningTotal: running,
    planTotal: planTotal,
    action: action,
    done: finished,
    upcoming: upcoming,
    overMs: phase == GuidePhase.over ? math.max(0, elapsedMs - until) : 0,
  );
}
