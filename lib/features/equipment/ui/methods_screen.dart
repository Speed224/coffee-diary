import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/brew_method_config.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/sync/source_tag.dart';
import '../../../core/sync/sync_button.dart';
import '../../../core/ui/entity_list_page.dart';

/// Lists the brew methods in the user's order (drag or Move up/down):
/// shown first, hidden ones in their own section.
class MethodsScreen extends ConsumerWidget {
  const MethodsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final methods = ref.watch(brewMethodsProvider);
    final recipes = ref.watch(recipesProvider);
    final repo = ref.read(methodsRepositoryProvider);
    final all = methods.value;
    final stored = recipes.value;

    final tag = watchSourceTags(context, ref, 'methods');
    List<EntitySection>? sections;
    if (all != null && stored != null) {
      final counts = <String, int>{};
      for (final r in stored) {
        counts[r.methodId] = (counts[r.methodId] ?? 0) + 1;
      }
      EntityRow row(BrewMethod m) => EntityRow(
        id: m.id,
        icon: methodIconData(m.methodIcon),
        title: methodLabel(l10n, m),
        tag: m.isBuiltIn ? null : tag(m.id),
        subtitle: l10n.methodRecipeCount(counts[m.id] ?? 0),
        onTap: () => context.push(AppRoutes.methodEdit(m.id)),
        actions: [
          EntityAction(
            icon: m.archived
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            label: m.archived ? l10n.methodShow : l10n.methodHide,
            onSelected: (_) => repo.setArchived(m.id, !m.archived),
          ),
          if (m.isBuiltIn)
            EntityAction(
              icon: Icons.restart_alt,
              label: l10n.methodReset,
              confirm: EntityConfirm(
                title: l10n.methodResetTitle,
                confirmLabel: l10n.methodReset,
              ),
              onSelected: (_) => repo.resetBuiltIn(m.id),
            )
          else
            EntityAction(
              icon: Icons.delete_outline,
              label: l10n.commonDelete,
              confirm: EntityConfirm(
                title: l10n.methodDeleteTitle,
                message: l10n.methodDeleteMessage(counts[m.id] ?? 0),
                confirmLabel: l10n.commonDelete,
                destructive: true,
              ),
              onSelected: (_) => repo.delete(m.id),
            ),
        ],
      );
      final sorted = sortMethods(all, l10n);
      sections = [
        // The user's order; hidden rows keep theirs, after the shown ones.
        EntitySection(
          onReorder: repo.reorder,
          rows: [
            for (final m in sorted)
              if (!m.archived) row(m),
          ],
        ),
        EntitySection(
          title: l10n.methodsHidden,
          rows: [
            for (final m in sorted)
              if (m.archived) row(m),
          ],
        ),
      ];
    }

    return EntityListPage(
      title: l10n.equipmentMethods,
      actions: const [
        SyncButton(targets: {'methods', 'recipes'}),
      ],
      sections: sections,
      failed: methods.hasError || recipes.hasError,
      emptyIcon: Icons.local_cafe_outlined,
      emptyTitle: l10n.equipmentMethods,
      addLabel: l10n.methodAdd,
      onAdd: () => context.push(AppRoutes.methodNew),
      inUseMessage: l10n.methodInUse,
    );
  }
}
