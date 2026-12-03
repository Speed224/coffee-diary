import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/db/app_database.dart';
import '../../../../core/equipment/equipment_providers.dart';
import '../../../../core/equipment/recipe_tag.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/sync/source_tag.dart';
import '../../../../core/sync/sync_providers.dart';
import '../../../../core/ui/choice_sheet.dart';
import '../../../../core/ui/picker_field.dart';
import '../../../../core/utils/fold.dart';

/// The brew form's recipe picker: the recipes of [methodId] by name with
/// their source tag, the linked recipe [recipeId] as value, and a clear.
class BrewRecipeField extends ConsumerWidget {
  /// Creates the field.
  const BrewRecipeField({
    required this.methodId,
    required this.recipeId,
    required this.onPicked,
    required this.onCleared,
    super.key,
  });

  /// The brew's method; only its recipes are offered.
  final String methodId;

  /// The linked recipe, if any.
  final String? recipeId;

  /// Called with the recipe the user picked.
  final ValueChanged<Recipe> onPicked;

  /// Called when the user unlinks the recipe.
  final VoidCallback onCleared;

  Future<void> _pick(
    BuildContext context,
    WidgetRef ref,
    List<Recipe> recipes,
  ) async {
    final tags = ref.read(sourceTagsProvider('recipes')).value;
    final picked = await showPickSheet<Recipe>(
      context: context,
      title: context.l10n.fieldRecipe,
      options: recipes,
      labelOf: (r) => r.name,
      tagOf: (r) => recipeTag(context, r, sourceTagChip(context, tags, r.id)),
      searchable: true,
    );
    if (picked != null && context.mounted) onPicked(picked.value);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(recipesProvider).value ?? const <Recipe>[];
    // Loaded here so the sheet has the source tags at once.
    ref.watch(sourceTagsProvider('recipes'));
    final recipes = [
      for (final r in all)
        if (r.methodId == methodId) r,
    ]..sort((a, b) => compareFolded(a.name, b.name));
    final linked = all.where((r) => r.id == recipeId).firstOrNull;
    return PickerField(
      label: context.l10n.fieldRecipe,
      value: linked?.name,
      onTap: () => _pick(context, ref, recipes),
      onClear: linked == null ? null : onCleared,
    );
  }
}
