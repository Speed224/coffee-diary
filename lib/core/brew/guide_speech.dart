import 'guided_plan.dart';
import 'recipe_plan.dart';

/// The steps of [g] to announce at [elapsedMs] (R19, BT15).
///
/// [announced] is how many steps of the plan (in time order) were read so
/// far; the next ones whose planned start, moved by [shiftMs], is at most
/// [lead] away are returned, with the count after them. A step at most
/// [lead] after the one before it is read together with it. Steps already
/// due (a resume, a skip) come at once. Pure: the caller keeps the count.
({List<RecipeStep> steps, int announced}) guideAnnouncements(
  GuidedPlan g, {
  required int elapsedMs,
  required int shiftMs,
  required int announced,
  Duration lead = stepLead,
}) {
  // By start; equal starts keep the plan's order.
  final indexed = [...g.plan.steps.indexed]
    ..sort((a, b) {
      final t = (a.$2.startMs ?? 0).compareTo(b.$2.startMs ?? 0);
      return t != 0 ? t : a.$1.compareTo(b.$1);
    });
  final steps = [for (final (_, s) in indexed) s];
  final limit = elapsedMs + lead.inMilliseconds;
  final out = <RecipeStep>[];
  var n = announced;
  int? last;
  while (n < steps.length) {
    final at = (steps[n].startMs ?? 0) + shiftMs;
    final close = last != null && at - last <= lead.inMilliseconds;
    if (at > limit && !close) break;
    out.add(steps[n]);
    last = at;
    n++;
  }
  return (steps: out, announced: n);
}
