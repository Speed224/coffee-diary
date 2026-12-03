import 'package:material_ui/material_ui.dart';

import '../../../core/brew/recipe_plan.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/recipe_step_icon.dart';
import '../../../core/ui/reorder_handle.dart';
import '../../../core/ui/reorder_list.dart';
import '../../../core/ui/step_row.dart';
import '../../../core/ui/times_block.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/utils/durations.dart';
import 'recipe_plan_controller.dart';
import 'recipe_step_sheet.dart';

/// The "Steps" section of a guided recipe (ADR-0049): one [StepRow] per step
/// sorted by time (drag or Move up / Move down moves a step between time
/// slots), the `+` that adds a step, then the planned total and the
/// planned end. Tapping a row opens its sheet; rule violations show under the
/// row and block Save.
class RecipeStepsEditor extends StatelessWidget {
  /// Creates the section over [controller]. [hasPours] is whether the method
  /// can hold timed pours (a hint says so when not).
  const RecipeStepsEditor({
    required this.controller,
    required this.hasPours,
    this.onEdited,
    super.key,
  });

  /// Holds the typed steps.
  final RecipePlanController controller;

  /// Whether the method has pours.
  final bool hasPours;

  /// Called after a step is added, removed or edited in its sheet.
  final VoidCallback? onEdited;

  static String _time(int? ms) =>
      ms == null ? '--' : formatBrewDuration(Duration(milliseconds: ms));

  String _problem(AppLocalizations l10n, RecipeStepProblem p) => switch (p) {
    RecipeStepProblem.timeRequired => l10n.recipeStepTimeRequired,
    RecipeStepProblem.endBeforeStart => l10n.recipeStepEndBeforeStart,
    RecipeStepProblem.overlap => l10n.recipeStepOverlap,
    RecipeStepProblem.afterEnd => l10n.recipeStepAfterEnd,
    RecipeStepProblem.textRequired => l10n.validationRequired,
    RecipeStepProblem.gramsInvalid => l10n.validationNumber,
  };

  Future<void> _add(BuildContext context) async {
    final kinds = controller.addable();
    final picked = await showPickSheet<RecipeStepKind>(
      context: context,
      title: context.l10n.recipeAddStep,
      options: kinds,
      labelOf: (k) => k.label(context),
      leadingOf: (k) => Icon(k.icon),
    );
    if (picked == null || !context.mounted) return;
    final entry = controller.add(picked.value);
    onEdited?.call();
    await showRecipeStepSheet(context, entry: entry, onEdited: onEdited);
  }

  void _move(int from, int to) {
    controller.moveStep(from, to);
    onEdited?.call();
  }

  Widget _row(
    BuildContext context,
    int i,
    int firstMovable,
    int lastMovable,
    RecipeStepEntry e,
    int? pourNumber,
    RecipeStepProblem? problem,
  ) {
    final l10n = context.l10n;
    final start = e.startMs;
    final end = e.endMs;
    final time = e.kind.isWater
        ? '${_time(start)}–${_time(end)}'
        : _time(start);
    final label = switch (e.kind) {
      RecipeStepKind.note => e.text.text.trim(),
      RecipeStepKind.pour => l10n.pourGramsNumbered(pourNumber ?? 1),
      _ => e.kind.label(context),
    };
    final gramsValue = e.kind.isWater ? e.gramsValue : null;
    final grams = gramsValue == null ? null : l10n.unitGramsDecimal(gramsValue);
    final movable = e.startMs != null && i >= firstMovable && i <= lastMovable;
    final spoken = e.kind.isWater
        ? l10n.recipeStepWindow(_time(start), _time(end))
        : _time(start);
    return StepRow(
      leading: movable
          ? ReorderHandle(
              index: i,
              label: [label, spoken].where((s) => s.isNotEmpty).join(', '),
              onMoveUp: i > firstMovable ? () => _move(i, i - 1) : null,
              onMoveDown: i < lastMovable ? () => _move(i, i + 1) : null,
            )
          : const SizedBox.square(dimension: Sizes.minTouch),
      icon: e.kind.icon,
      time: time,
      label: label,
      grams: grams,
      error: problem == null ? null : _problem(l10n, problem),
      semanticsLabel: [
        if (e.kind == RecipeStepKind.note) e.kind.label(context),
        label,
        spoken,
        ?grams,
      ].where((s) => s.isNotEmpty).join(', '),
      onTap: () => showRecipeStepSheet(context, entry: e, onEdited: onEdited),
      onDelete: () {
        controller.remove(e);
        onEdited?.call();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final entries = controller.stepEntries;
        final problems = controller.problems();
        var pourNumber = 0;
        final numbers = {
          for (final e in entries)
            if (e.kind == RecipeStepKind.pour) e: ++pourNumber,
        };
        final total = controller.toPlan().total;
        final end = controller.plannedEndMs;
        // The leading Blooming is pinned; blank-time rows (last) stay put.
        final firstMovable = entries.firstOrNull?.kind == RecipeStepKind.bloom
            ? 1
            : 0;
        final lastMovable = entries.lastIndexWhere((e) => e.startMs != null);
        final canAdd = controller.addable().isNotEmpty;
        return TimesBlock(
          title: l10n.recipeSteps,
          icon: Icons.format_list_numbered,
          poursLabel: false,
          pours: [
            if (!hasPours)
              Text(
                l10n.recipeStepsNoPours,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            // Cross-step rules block Save through the form validator.
            FormField<void>(
              validator: (_) => controller.problems().isEmpty ? null : '',
              builder: (_) => const SizedBox.shrink(),
            ),
            if (entries.isNotEmpty)
              ReorderList<RecipeStepEntry>(
                items: entries,
                keyOf: (e) => e.key,
                onMove: _move,
                itemBuilder: (context, i, e) => _row(
                  context,
                  i,
                  firstMovable,
                  lastMovable,
                  e,
                  e.kind == RecipeStepKind.pour ? numbers[e] : null,
                  problems[e],
                ),
              ),
          ],
          poursFooter: canAdd
              ? HandedAlign(
                  child: IconButton(
                    onPressed: () => _add(context),
                    icon: const Icon(addIcon),
                    tooltip: l10n.recipeAddStep,
                  ),
                )
              : null,
          total: total == null && end == null
              ? null
              : Column(
                  children: [
                    if (total != null)
                      TimesRow(
                        label: l10n.recipePlannedTotal,
                        time: l10n.unitGramsDecimal(total),
                        emphasized: true,
                      ),
                    if (end != null)
                      TimesRow(
                        label: l10n.recipePlannedEnd,
                        time: _time(end),
                        emphasized: true,
                      ),
                  ],
                ),
        );
      },
    );
  }
}
