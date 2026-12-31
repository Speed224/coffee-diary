import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/grinder_labels.dart';
import '../../../core/equipment/ordered_sections.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/sync/source_tag.dart';
import '../../../core/sync/sync_button.dart';
import '../../../core/ui/entity_list_page.dart';
import '../../../core/ui/waiting_page.dart';

/// Lists the grinders in the user's order (drag or Move up/down), archived
/// ones in their own section.
class GrindersScreen extends ConsumerWidget {
  const GrindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final grinders = ref.watch(grindersProvider);
    final all = grinders.value;
    final tag = watchSourceTags(context, ref, 'grinders');
    return EntityListPage(
      title: l10n.equipmentGrinders,
      actions: const [
        SyncButton(targets: {'grinders'}),
      ],
      sections: all == null
          ? null
          : orderedSections(
              items: all,
              repository: ref.read(grindersRepositoryProvider),
              rowOf: (g, actions) => EntityRow(
                id: g.id,
                title: g.name,
                subtitle: grinderSummary(l10n, g) ?? g.notes?.split('\n').first,
                leading: const Icon(grinderIcon),
                tag: tag(g.id),
                onTap: () => context.push(AppRoutes.grinderEdit(g.id)),
                actions: actions,
              ),
              archivedTitle: l10n.grindersArchived,
              deleteTitle: l10n.grinderDeleteTitle,
              l10n: l10n,
            ),
      failed: grinders.loadFailed,
      emptyIcon: grinderIcon,
      emptyTitle: l10n.grindersEmptyTitle,
      emptyMessage: '${l10n.grindersEmptyMessage}\n${l10n.emptySyncHint}',
      addLabel: l10n.grinderAdd,
      onAdd: () => context.push(AppRoutes.grinderNew),
      inUseMessage: l10n.grinderInUse,
    );
  }
}
