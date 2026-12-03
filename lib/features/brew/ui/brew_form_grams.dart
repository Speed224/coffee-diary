import 'package:material_ui/material_ui.dart';

import '../../../core/brew/brew_timing.dart';
import '../../../core/brew/pour_grams.dart';
import '../../../core/brew/pour_grams_controller.dart';
import '../../../core/brew/recipe_plan.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/numbers.dart';
import 'timer/brew_timer.dart';
import 'widgets/brew_pours_block.dart';

/// The grams of the brew form beside its timer (ADR-0047): the pours' grams,
/// the recipe plan they came from, and the link to the water field.
///
/// The link fills an empty water with the sum once every part has grams and
/// gives the "Pours add up to" hint otherwise. A water it filled follows the
/// pours on every grams and timer change (pause, undo, reset, edited times)
/// and is emptied again when they no longer add up; it never overwrites a
/// value the user typed.
class BrewFormGrams {
  /// Links `timer` and the water field `water`; the grams start from
  /// [initial] (the stored brew's).
  BrewFormGrams({
    required String locale,
    required this._timer,
    required this._water,
    BrewTiming initial = const BrewTiming(),
  }) : grams = PourGramsController(locale: locale)..load(initial) {
    grams.addListener(_linkWater);
    _timer.addListener(_linkWater);
  }

  final BrewTimer _timer;
  final TextEditingController _water;

  /// The typed grams of the bloom water and of each pour.
  final PourGramsController grams;

  /// The water text the link filled; while the field holds it, it follows
  /// the pours.
  String? _filled;

  /// The last plan the form loaded into [grams]; null before any.
  RecipePlan? _loadedPlan;

  /// The marks the pours block shows: paused or loaded times only.
  BrewTiming? get pausedMarks =>
      _timer.status == TimerStatus.paused ? _timer.marks : null;

  /// Loads [plan] into the grams (a picked recipe, a reset).
  void loadPlan(RecipePlan plan) {
    _loadedPlan = plan;
    grams.loadPlan(plan);
  }

  /// Loads a picked recipe's [plan] while the grams hold nothing the user
  /// typed: blank, or still the plan the form loaded (typed grams win).
  void offerPlan(RecipePlan plan) {
    final untouched =
        grams.isBlank ||
        (_loadedPlan != null && grams.sameGramsAs(_loadedPlan!));
    if (untouched) loadPlan(plan);
  }

  /// Runs the link on the pours the form shows: paused or loaded marks,
  /// none when idle (reset, cleared times); skipped while running.
  void _linkWater() {
    final marks = switch (_timer.status) {
      TimerStatus.paused => _timer.marks,
      TimerStatus.idle => const BrewTiming(),
      _ => null,
    };
    if (marks == null) return;
    final text = _water.text.trim();
    final own = _filled != null && text == _filled;
    if (text.isNotEmpty && !own) return;
    final advice = brewWaterAdvice(marks, grams);
    final sum = advice.sum;
    final next = advice.advice == WaterAdvice.fill && sum != null
        ? formatFieldDecimal(grams.locale, sum)
        : '';
    if (next == text) return;
    _filled = next.isEmpty ? null : next;
    _water.text = next;
  }

  /// The hint under the water field when the typed [water] differs from the
  /// pours' sum; null otherwise or while the pours are not shown.
  String? waterHint(AppLocalizations l10n, double? water) {
    final marks = pausedMarks;
    if (marks == null) return null;
    final advice = brewWaterAdvice(marks, grams, water: water);
    final sum = advice.sum;
    if (advice.advice != WaterAdvice.mismatch || sum == null) return null;
    return l10n.brewPoursAddUp(l10n.unitGramsDecimal(sum));
  }

  /// Stops listening to the timer and disposes [grams]; call before the
  /// timer is disposed.
  void dispose() {
    _timer.removeListener(_linkWater);
    grams.dispose();
  }
}
