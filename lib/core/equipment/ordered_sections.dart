import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/entity_list_page.dart';
import 'equipment_order.dart';
import 'ordered_item.dart';

/// The [EntityListPage] sections of an [OrderedItem] list (grinders, waters):
/// active rows in the user's order (drag, Move up/down), then archived rows
/// under [archivedTitle]. Each row gets Archive/Unarchive and Delete (a
/// destructive confirm titled [deleteTitle]) as [rowOf]'s actions.
List<EntitySection> orderedSections<T extends OrderedItem>({
  required List<T> items,
  required OrderedItemsRepository<T> repository,
  required EntityRow Function(T item, List<EntityAction> actions) rowOf,
  required String archivedTitle,
  required String deleteTitle,
  required AppLocalizations l10n,
}) {
  EntityRow row(T item) => rowOf(item, [
    EntityAction(
      icon: item.archived ? Icons.unarchive_outlined : Icons.archive_outlined,
      label: item.archived ? l10n.commonUnarchive : l10n.commonArchive,
      onSelected: (_) => repository.setArchived(item.id, !item.archived),
    ),
    EntityAction(
      icon: Icons.delete_outline,
      label: l10n.commonDelete,
      confirm: EntityConfirm(
        title: deleteTitle,
        confirmLabel: l10n.commonDelete,
        destructive: true,
      ),
      onSelected: (_) => repository.delete(item.id),
    ),
  ]);
  final sorted = sortByUserOrder(items);
  return [
    // The user's order; archived rows keep theirs, after the shown ones.
    EntitySection(
      onReorder: repository.reorder,
      rows: [
        for (final i in sorted)
          if (!i.archived) row(i),
      ],
    ),
    EntitySection(
      title: archivedTitle,
      rows: [
        for (final i in sorted)
          if (i.archived) row(i),
      ],
    ),
  ];
}
