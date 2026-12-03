import 'package:material_ui/material_ui.dart';

import '../brew/recipe_plan.dart';
import '../l10n/l10n.dart';

/// The glyph of a recipe step kind (ADR-0049): one per kind, shared by the
/// editor rows, the add sheet and the guided card. Blooming keeps the timer's
/// flower.
extension RecipeStepKindUi on RecipeStepKind {
  /// The icon of this kind.
  IconData get icon => switch (this) {
    RecipeStepKind.bloom => Icons.local_florist,
    RecipeStepKind.pour => Icons.water_drop_outlined,
    RecipeStepKind.swirl => Icons.rotate_right,
    RecipeStepKind.stir => Icons.blender_outlined,
    RecipeStepKind.press => Icons.compress,
    RecipeStepKind.invert => Icons.swap_vert,
    RecipeStepKind.steep => Icons.hourglass_bottom,
    RecipeStepKind.drawdownEnd => Icons.flag_outlined,
    RecipeStepKind.note => Icons.notes,
  };

  /// The localized name ("Blooming", "Swirl", ...), by the enum name.
  String label(BuildContext context) => context.l10n.recipeStepKind(name);
}
