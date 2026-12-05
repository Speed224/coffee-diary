import 'dart:math' as math;

import 'brew_timing.dart';
import 'recipe_plan.dart';

export 'guide_progress.dart';

// The guide engine of a guided recipe (ADR-0049, spec r12 §4.1): the plan as
// a sorted list of events, and what the guided view shows at a given time.
// Pure Dart; the timer fires the events, the view only reads [guideProgress].

/// How long before a guided step the timer gives its lead cue
/// ([TimerEvent.stepSoon]) and the voice coach reads it (ADR-0056).
const Duration stepLead = Duration(seconds: 3);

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
