import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/equipment_order.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/grinder_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/entity_list_page.dart';

/// Lists the grinders in the user's order (drag or Move up/down), archived
/// ones in their own section.
class GrindersScreen extends ConsumerWidget {
  const GrindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final grinders = ref.watch(grindersProvider);
    final repo = ref.read(grindersRepositoryProvider);
    final all = grinders.value;

    List<EntitySection>? sections;
    if (all != null) {
      EntityRow row(Grinder g) => EntityRow(
        id: g.id,
        title: g.name,
        subtitle: grinderScaleSummary(l10n, g) ?? g.notes?.split('\n').first,
        icon: grinderIcon,
        onTap: () => context.push(AppRoutes.grinderEdit(g.id)),
        actions: [
          EntityAction(
            icon: g.archived
                ? Icons.unarchive_outlined
                : Icons.archive_outlined,
            label: g.archived ? l10n.commonUnarchive : l10n.commonArchive,
            onSelected: (_) => repo.setArchived(g.id, !g.archived),
          ),
          EntityAction(
            icon: Icons.delete_outline,
            label: l10n.commonDelete,
            confirm: EntityConfirm(
              title: l10n.grinderDeleteTitle,
              confirmLabel: l10n.commonDelete,
              destructive: true,
            ),
            onSelected: (_) => repo.delete(g.id),
          ),
        ],
      );
      final sorted = sortByUserOrder(all);
      sections = [
        // The user's order; hidden rows keep theirs, after the shown ones.
        EntitySection(
          onReorder: repo.reorder,
          rows: [
            for (final g in sorted)
              if (!g.archived) row(g),
          ],
        ),
        EntitySection(
          title: l10n.grindersArchived,
          rows: [
            for (final g in sorted)
              if (g.archived) row(g),
          ],
        ),
      ];
    }

    return EntityListPage(
      title: l10n.equipmentGrinders,
      sections: sections,
      failed: grinders.hasError,
      emptyIcon: grinderIcon,
      emptyTitle: l10n.grindersEmptyTitle,
      emptyMessage: l10n.grindersEmptyMessage,
      addLabel: l10n.grinderAdd,
      onAdd: () => context.push(AppRoutes.grinderNew),
      inUseMessage: l10n.grinderInUse,
    );
  }
}
