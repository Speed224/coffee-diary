import 'package:material_ui/material_ui.dart';

import '../../../core/brew/recipe_plan.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/duration_field.dart';
import '../../../core/ui/field_pair.dart';
import '../../../core/ui/pour_grams_field.dart';
import '../../../core/ui/recipe_step_icon.dart';
import '../../../core/ui/safe_bottom.dart';
import '../../../core/ui/tokens.dart';
import 'recipe_plan_controller.dart';

/// Opens the sheet of one guided step (ADR-0049). It edits [entry] live and
/// closes on dismiss (no OK); [onEdited] flags the form as edited.
Future<void> showRecipeStepSheet(
  BuildContext context, {
  required RecipeStepEntry entry,
  VoidCallback? onEdited,
}) => showSafeSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (_) => _RecipeStepSheet(entry: entry, onEdited: onEdited),
);

class _RecipeStepSheet extends StatelessWidget {
  const _RecipeStepSheet({required this.entry, this.onEdited});

  final RecipeStepEntry entry;
  final VoidCallback? onEdited;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final kind = entry.kind;
    final time = DurationField(
      label: l10n.recipeStepTime,
      controller: entry.start,
      required: true,
    );
    final grams = PourGramsField(
      controller: entry.grams,
      label: l10n.brewField('water'),
    );
    final end = DurationField(
      label: l10n.recipeStepEnd,
      controller: entry.end,
      required: true,
      validator: (d) {
        final start = kind == RecipeStepKind.bloom
            ? Duration.zero
            : entry.start.duration;
        return d != null && start != null && d <= start
            ? l10n.recipeStepEndBeforeStart
            : null;
      },
    );
    return Form(
      onChanged: onEdited,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Spacing.m, 0, Spacing.m, Spacing.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Spacing.m,
          children: [
            Row(
              spacing: Spacing.s,
              children: [
                Icon(kind.icon, color: theme.colorScheme.primary),
                Expanded(
                  child: Text(
                    kind.label(context),
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            if (kind.isWater) ...[
              FieldPair(
                kind == RecipeStepKind.bloom
                    ? TextFormField(
                        controller: entry.start,
                        readOnly: true,
                        enabled: false,
                        decoration: InputDecoration(
                          labelText: l10n.recipeStepStart,
                        ),
                      )
                    : DurationField(
                        label: l10n.recipeStepStart,
                        controller: entry.start,
                        required: true,
                      ),
                end,
              ),
              grams,
            ] else ...[
              time,
              if (kind == RecipeStepKind.note)
                TextFormField(
                  controller: entry.text,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: maxStepTextLength,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? l10n.validationRequired : null,
                  decoration: InputDecoration(labelText: l10n.recipeStepText),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
