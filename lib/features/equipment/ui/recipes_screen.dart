import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/brew_values.dart';
import '../../../core/equipment/brew_values_format.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/equipment/recipe_tag.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/sync/source_tag.dart';
import '../../../core/sync/sync_button.dart';
import '../../../core/ui/entity_list_page.dart';
import '../../../core/ui/waiting_page.dart';
import '../../../core/utils/fold.dart';

/// Lists the recipes, one section per method that has some.
class RecipesScreen extends ConsumerWidget {
  const RecipesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final methods = ref.watch(brewMethodsProvider);
    final recipes = ref.watch(recipesProvider);
    final grinders = ref.watch(grindersProvider);
    final repo = ref.read(recipesRepositoryProvider);
    final allMethods = methods.value;
    final stored = recipes.value;

    final tag = watchSourceTags(context, ref, 'recipes');
    List<EntitySection>? sections;
    if (allMethods != null && stored != null) {
      final grinderById = {
        for (final g in grinders.value ?? const <Grinder>[]) g.id: g,
      };
      EntityRow row(Recipe r, BrewMethod m) => EntityRow(
        id: r.id,
        title: r.name,
        tag: recipeTag(context, r, tag(r.id)),
        subtitle: brewValuesSummary(
          l10n,
          r.values,
          basis: m.ratioBasis,
          grinder: grinderById[r.grinderId],
        ),
        onTap: () => context.push(AppRoutes.recipeEdit(r.id)),
        actions: [
          EntityAction(
            icon: Icons.delete_outline,
            label: l10n.commonDelete,
            confirm: EntityConfirm(
              title: l10n.recipeDeleteTitle,
              confirmLabel: l10n.commonDelete,
              destructive: true,
            ),
            onSelected: (_) => repo.delete(r.id),
          ),
        ],
      );
      sections = [
        for (final m in sortMethods(allMethods, l10n))
          EntitySection(
            title: methodLabel(l10n, m),
            rows: [
              for (final r in [
                ...stored.where((r) => r.methodId == m.id),
              ]..sort((a, b) => compareFolded(a.name, b.name)))
                row(r, m),
            ],
          ),
      ];
    }

    return EntityListPage(
      title: l10n.equipmentRecipes,
      actions: const [
        SyncButton(targets: {'methods', 'recipes'}),
      ],
      sections: sections,
      failed: methods.hasError || recipes.loadFailed,
      emptyIcon: Icons.menu_book_outlined,
      emptyTitle: l10n.recipesEmptyTitle,
      emptyMessage: l10n.recipesEmptyMessage,
      addLabel: l10n.recipeAdd,
      onAdd: () => context.push(AppRoutes.recipeNew()),
    );
  }
}
