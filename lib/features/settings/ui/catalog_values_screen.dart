import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/catalog/catalog_providers.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/sync/source_tag.dart';
import '../../../core/sync/sync_button.dart';
import '../../../core/sync/sync_targets.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/entity_list_page.dart';
import '../../../core/ui/waiting_page.dart';

/// The custom values of one catalog [kind]: add, rename, delete.
class CatalogValuesScreen extends ConsumerWidget {
  const CatalogValuesScreen(this.kind, {super.key});

  final CatalogKind kind;

  /// Deletes [item]; a used one asks for a replacement first.
  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    CatalogItem item,
    List<CatalogItem> sorted,
    int count,
  ) async {
    final l10n = context.l10n;
    final repo = ref.read(catalogRepositoryProvider);
    final label = catalogLabel(l10n, item);
    if (count == 0) {
      final ok = await showConfirmDialog(
        context: context,
        title: l10n.catalogDeleteTitle,
        confirmLabel: l10n.commonDelete,
        destructive: true,
      );
      if (ok) await repo.deleteCustom(item.id);
      return;
    }
    final picked = await showPickSheet<CatalogItem?>(
      context: context,
      title: l10n.catalogReplaceTitle(label, count),
      options: [
        null,
        for (final o in sorted)
          if (o.id != item.id) o,
      ],
      labelOf: (o) =>
          o == null ? l10n.catalogRemoveEverywhere : catalogLabel(l10n, o),
      searchable: true,
    );
    if (picked != null) await repo.replace(item.id, picked.value?.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final items = ref.watch(catalogItemsProvider(kind));
    final usage = ref.watch(catalogUsageProvider(kind));
    final all = items.value;
    final used = usage.value;

    final target = catalogTargetKey(kind);
    final tag = watchSourceTags(context, ref, target);
    List<EntitySection>? sections;
    if (all != null && used != null) {
      final sorted = sortCatalog(all, l10n);
      sections = [
        EntitySection(
          rows: [
            for (final item in sorted)
              if (item.builtInKey == null)
                EntityRow(
                  id: item.id,
                  title: catalogLabel(l10n, item),
                  tag: tag(item.id),
                  subtitle: l10n.catalogUsage(used[item.id] ?? 0),
                  onTap: () =>
                      context.push(AppRoutes.catalogValueEdit(kind, item.id)),
                  actions: [
                    EntityAction(
                      icon: Icons.delete_outline,
                      label: l10n.commonDelete,
                      onSelected: (ctx) =>
                          _delete(ctx, ref, item, sorted, used[item.id] ?? 0),
                    ),
                  ],
                ),
          ],
        ),
      ];
    }

    return EntityListPage(
      title: l10n.catalogKindPlural(kind.name),
      actions: [
        SyncButton(targets: {target}),
      ],
      sections: sections,
      failed: items.hasError || usage.loadFailed,
      emptyIcon: Icons.list_alt_outlined,
      emptyTitle: l10n.catalogCustomEmptyTitle,
      emptyMessage: l10n.catalogCustomEmptyMessage,
      addLabel: l10n.catalogAddValue,
      onAdd: () => context.push(AppRoutes.catalogValueNew(kind)),
    );
  }
}
