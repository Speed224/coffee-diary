import 'package:material_ui/material_ui.dart' show StringCharacters;

import 'brew_timing.dart' show maxBrewTime;
import 'pour_grams.dart';
import 'recipe_plan.dart';

// The rules of a recipe plan (ADR-0049), split from recipe_plan.dart, which
// re-exports them: repository, import, sync and the form share
// [checkRecipePlan].

/// Checks [p] and returns it (a guided plan sorted by time, stable). Throws
/// [ArgumentError] or [RangeError]. The only place the plan rules live.
RecipePlan checkRecipePlan(RecipePlan p) {
  final steps = p.steps;
  if (steps.length > maxRecipeSteps) {
    throw ArgumentError.value(steps.length, 'steps', 'too many');
  }
  _count(steps, RecipeStepKind.pour, maxPlannedPours);
  _count(steps, RecipeStepKind.bloom, 1);
  _count(steps, RecipeStepKind.drawdownEnd, 1);
  for (final s in steps) {
    _checkStep(s);
  }
  if (steps.isEmpty) return p;
  final timed = steps.where((s) => s.startMs != null).length;
  if (timed != 0 && timed != steps.length) {
    throw ArgumentError.value(timed, 'steps', 'times on some steps only');
  }
  return timed == 0 ? _checkGramsOnly(p) : _checkGuided(p);
}

void _count(List<RecipeStep> steps, RecipeStepKind kind, int max) {
  if (steps.where((s) => s.kind == kind).length > max) {
    throw ArgumentError.value(kind.name, 'steps', 'too many');
  }
}

/// Rules of one step that need no other step.
void _checkStep(RecipeStep s) {
  if (s.kind.isWater) {
    if (s.text != null) throw ArgumentError.value(s.text, 'text', 'not a note');
    if (s.grams case final g?) checkPourGrams(g, 'grams');
  } else if (s.kind == RecipeStepKind.note) {
    if (s.grams != null || s.endMs != null) {
      throw ArgumentError.value(s.kind.name, 'steps', 'a note has only text');
    }
    final text = s.text;
    if (text == null ||
        text.isEmpty ||
        text != text.trim() ||
        text.characters.length > maxStepTextLength ||
        text.contains('\n') ||
        text.contains('\r')) {
      throw ArgumentError.value(text, 'text', 'not a valid note text');
    }
  } else if (s.grams != null || s.endMs != null || s.text != null) {
    throw ArgumentError.value(s.kind.name, 'steps', 'an action has no values');
  }
}

RecipePlan _checkGramsOnly(RecipePlan p) {
  for (final (i, s) in p.steps.indexed) {
    if (!s.kind.isWater) {
      throw ArgumentError.value(s.kind.name, 'steps', 'needs a time');
    }
    if (s.grams == null) throw ArgumentError.value(null, 'grams', 'missing');
    if (s.endMs != null) throw ArgumentError.value(s.endMs, 'endMs', 'no time');
    if (s.kind == RecipeStepKind.bloom && i != 0) {
      throw ArgumentError.value(i, 'steps', 'Blooming is not first');
    }
  }
  return p;
}

RecipePlan _checkGuided(RecipePlan p) {
  final limit = maxBrewTime.inMilliseconds;
  for (final s in p.steps) {
    final start = s.startMs!;
    if (start < 0 || start > limit) {
      throw RangeError.value(start, 'startMs', 'out of 0-$limit');
    }
    if (s.kind.isWater) {
      final end = s.endMs;
      if (end == null || end <= start) {
        throw ArgumentError.value(end, 'endMs', 'must be after startMs');
      }
      if (end > limit) throw RangeError.value(end, 'endMs', 'out of 0-$limit');
      if (s.kind == RecipeStepKind.bloom && start != 0) {
        throw ArgumentError.value(start, 'startMs', 'Blooming starts at 0');
      }
    }
  }
  // Stable sort by start time.
  final indexed = [for (final (i, s) in p.steps.indexed) (i, s)]
    ..sort((a, b) {
      final c = a.$2.startMs!.compareTo(b.$2.startMs!);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  final sorted = [for (final (_, s) in indexed) s];
  var waterEnd = 0;
  var firstWater = true;
  for (final s in sorted) {
    if (!s.kind.isWater) continue;
    if (s.kind == RecipeStepKind.bloom && !firstWater) {
      throw ArgumentError.value(s.startMs, 'steps', 'Blooming is not first');
    }
    if (s.startMs! < waterEnd) {
      throw ArgumentError.value(s.startMs, 'steps', 'overlaps the step before');
    }
    waterEnd = s.endMs!;
    firstWater = false;
  }
  for (final s in sorted) {
    if (s.kind != RecipeStepKind.drawdownEnd) continue;
    final last = sorted.fold<int>(
      waterEnd,
      (a, o) => o.startMs! > a ? o.startMs! : a,
    );
    if (s.startMs! < last) {
      throw ArgumentError.value(s.startMs, 'steps', 'not the last step');
    }
  }
  return RecipePlan(sorted);
}
