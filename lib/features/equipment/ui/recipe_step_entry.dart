import 'package:material_ui/material_ui.dart';

import '../../../core/brew/pour_grams.dart';
import '../../../core/brew/recipe_plan.dart';
import '../../../core/ui/duration_field.dart';
import '../../../core/utils/numbers.dart';

/// A rule of a guided plan that one step breaks; the editor shows it as a
/// line under the row and it blocks Save (the repository's `checkRecipePlan`
/// stays the one rule: these only say which row breaks it).
enum RecipeStepProblem {
  /// A time is blank or unreadable.
  timeRequired,

  /// A water step ends at or before its start.
  endBeforeStart,

  /// A water step starts before the one before it ends.
  overlap,

  /// The step comes after Drawdown ends.
  afterEnd,

  /// A note has no text.
  textRequired,

  /// The grams are not a valid pour amount.
  gramsInvalid,
}

/// The typed fields of one step (ADR-0049); the [key] keeps its row while
/// others go or sort.
class RecipeStepEntry {
  RecipeStepEntry(
    this.kind, {
    required String locale,
    RecipeStep? from,
    this.lazy = false,
  }) : start = DurationController(initial: _ms(from?.startMs)),
       end = DurationController(initial: _ms(from?.endMs)),
       grams = TextEditingController(
         text: formatFieldDecimal(locale, from?.grams),
       ),
       text = TextEditingController(text: from?.text);

  static Duration? _ms(int? ms) =>
      ms == null ? null : Duration(milliseconds: ms);

  /// What the step is.
  final RecipeStepKind kind;

  /// Start time (water steps and actions; the Blooming start is always 0).
  final DurationController start;

  /// End time (water steps).
  final DurationController end;

  /// Planned grams (water steps).
  final TextEditingController grams;

  /// A note's text.
  final TextEditingController text;

  /// Identity for keyed rows.
  final Key key = UniqueKey();

  /// Created by the grams-only Blooming field, not yet a step of its own.
  final bool lazy;

  /// Whether this is such an empty stand-in (not part of any plan).
  bool get isPlaceholder =>
      lazy &&
      grams.text.trim().isEmpty &&
      start.text.trim().isEmpty &&
      end.text.trim().isEmpty;

  /// Start in ms; the Blooming start is 0; null when blank or unreadable.
  int? get startMs =>
      kind == RecipeStepKind.bloom ? 0 : start.duration?.inMilliseconds;

  /// End in ms; null when blank, unreadable or not a water step.
  int? get endMs => kind.isWater ? end.duration?.inMilliseconds : null;

  /// The typed grams, or null when blank or unreadable.
  double? get gramsValue => parseDecimal(grams.text);

  /// Whether the grams text is blank or a valid pour amount.
  bool get gramsValid {
    if (grams.text.trim().isEmpty) return true;
    final g = gramsValue;
    if (g == null) return false;
    try {
      checkPourGrams(g, 'grams');
      return true;
    } on ArgumentError {
      return false;
    }
  }

  /// Disposes the controllers.
  void dispose() {
    start.dispose();
    end.dispose();
    grams.dispose();
    text.dispose();
  }
}
