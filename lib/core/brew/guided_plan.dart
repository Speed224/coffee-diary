import 'dart:math' as math;

import 'brew_timing.dart';
import 'recipe_plan.dart';

// The guide engine of a guided recipe (ADR-0049, spec r12 §4.1): the plan as
// a sorted list of events, and what the guided view shows at a given time.
// Pure Dart; the timer fires the events, the view only reads [guideProgress].

/// What happens at a planned instant.
enum GuideEventKind {
  /// The Blooming water stops (the Blooming itself starts at Start).
  bloomPourEnd,

  /// A pour starts (not one at 0:00: Start opens it).
  pourStart,

  /// A pour stops.
  pourEnd,

  /// A fixed action or a note.
  action,

  /// The planned end (Drawdown ends).
  end,
}

/// One planned event: [atMs] is the planned (unshifted) time and [step] the
/// index of its step in the plan.
typedef GuideEvent = ({GuideEventKind kind, int atMs, int step});

/// A guided [RecipePlan] as events. The plan must be guided and checked.
class GuidedPlan {
  /// Creates the events of [plan]; throws [ArgumentError] when it has no
  /// times.
  GuidedPlan(this.plan) : events = _events(plan) {
    final ends = <int>[];
    for (var i = events.length - 1; i >= 0; i--) {
      final same =
          i + 1 < events.length && events[i + 1].atMs == events[i].atMs;
      ends.insert(0, same ? ends.first : i + 1);
    }
    _groupEnds = ends;
  }

  /// The plan.
  final RecipePlan plan;

  /// The events sorted by time; ties: pour end, bloom water end, pour
  /// start, action, end.
  final List<GuideEvent> events;

  late final List<int> _groupEnds;

  /// Whether the plan has a Blooming step (Start opens the Blooming water).
  bool get startsWithBloom =>
      plan.steps.any((s) => s.kind == RecipeStepKind.bloom);

  /// Whether a pour is planned at 0:00 without Blooming (Start opens it).
  bool get startsWithPour =>
      !startsWithBloom &&
      plan.steps.any((s) => s.kind == RecipeStepKind.pour && s.startMs == 0);

  /// The planned end in ms.
  int get endMs => plan.endMs ?? 0;

  /// The pours of the plan.
  int get pourCount =>
      plan.steps.where((s) => s.kind == RecipeStepKind.pour).length;

  /// The index after the last event at the same time as event [from].
  int groupEnd(int from) => _groupEnds[from];

  static List<GuideEvent> _events(RecipePlan plan) {
    if (!plan.isGuided) throw ArgumentError.value(plan, 'plan', 'not guided');
    final bloom = plan.steps.any((s) => s.kind == RecipeStepKind.bloom);
    final out = <GuideEvent>[];
    for (final (i, s) in plan.steps.indexed) {
      switch (s.kind) {
        case RecipeStepKind.bloom:
          out.add((kind: GuideEventKind.bloomPourEnd, atMs: s.endMs!, step: i));
        case RecipeStepKind.pour:
          if (bloom || s.startMs != 0) {
            out.add((
              kind: GuideEventKind.pourStart,
              atMs: s.startMs!,
              step: i,
            ));
          }
          out.add((kind: GuideEventKind.pourEnd, atMs: s.endMs!, step: i));
        case RecipeStepKind.drawdownEnd:
          out.add((kind: GuideEventKind.end, atMs: s.startMs!, step: i));
        default:
          out.add((kind: GuideEventKind.action, atMs: s.startMs!, step: i));
      }
    }
    int rank(GuideEventKind k) => switch (k) {
      GuideEventKind.pourEnd => 0,
      GuideEventKind.bloomPourEnd => 1,
      GuideEventKind.pourStart => 2,
      GuideEventKind.action => 3,
      GuideEventKind.end => 4,
    };
    final indexed = [for (final (i, e) in out.indexed) (i, e)]
      ..sort((a, b) {
        final t = a.$2.atMs.compareTo(b.$2.atMs);
        if (t != 0) return t;
        final r = rank(a.$2.kind).compareTo(rank(b.$2.kind));
        return r != 0 ? r : a.$1.compareTo(b.$1);
      });
    return [for (final (_, e) in indexed) e];
  }
}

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
    this.next,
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

  /// The step after this phase; null when nothing is left.
  final GuideNext? next;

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

  GuideNext? next;
  if (phase != GuidePhase.over) {
    for (final i in pending) {
      final k = events[i].kind;
      if (k == GuideEventKind.pourEnd || k == GuideEventKind.bloomPourEnd) {
        continue;
      }
      next = (
        step: steps[events[i].step],
        atMs: at(i),
        pour: pourNumbers[events[i].step],
        waitsBefore: at(i) > until,
      );
      break;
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
    next: next,
    overMs: phase == GuidePhase.over ? math.max(0, elapsedMs - until) : 0,
  );
}

/// The timing the guided strip draws: what [recorded] holds, and the planned
/// (shifted) rest of the plan. The total is the planned end, or [elapsedMs]
/// once past it. Never checked: for display only.
BrewTiming guidedStripTiming(
  GuidedPlan g,
  BrewTiming recorded, {
  required int shiftMs,
  required int elapsedMs,
}) {
  final steps = g.plan.steps;
  final bloom = steps.where((s) => s.kind == RecipeStepKind.bloom).firstOrNull;
  final pours = steps.where((s) => s.kind == RecipeStepKind.pour).toList();
  int planned(int ms) => ms + shiftMs;
  final total = math.max(planned(g.endMs), elapsedMs);
  final intervals = <PourInterval>[
    for (final (i, p) in pours.indexed)
      if (i < recorded.pours.length)
        PourInterval(
          recorded.pours[i].startMs,
          recorded.pours[i].endMs ?? planned(p.endMs!),
        )
      else
        PourInterval(planned(p.startMs!), planned(p.endMs!)),
  ];
  return BrewTiming(
    totalMs: total,
    bloomPourEndMs: bloom == null
        ? null
        : recorded.bloomPourEndMs ?? planned(bloom.endMs!),
    bloomEndMs: bloom == null
        ? null
        : intervals.isNotEmpty
        ? intervals.first.startMs
        : total,
    pours: intervals,
  );
}
