import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../ui/status_chip.dart';
import '../ui/tokens.dart';
import 'brew_values.dart';

/// The tag after a recipe's name in lists and pickers: the "Guided" chip of a
/// guided recipe (ADR-0049) beside its [sourceTag] (ADR-0043). Null when
/// there is neither.
Widget? recipeTag(BuildContext context, Recipe recipe, Widget? sourceTag) {
  if (!recipe.plan.isGuided) return sourceTag;
  return Wrap(
    spacing: Spacing.xs,
    runSpacing: Spacing.xs,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      StatusChip(
        label: context.l10n.recipeGuidedTag,
        tone: StatusTone.neutral,
        dense: true,
      ),
      ?sourceTag,
    ],
  );
}
