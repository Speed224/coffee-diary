import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/catalog/catalog_providers.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/name_form_page.dart';
import '../../../core/ui/waiting_page.dart';
import '../../../core/utils/fold.dart';

/// Adds a custom value of [kind], or renames the custom value [itemId].
class CatalogValueFormScreen extends ConsumerWidget {
  const CatalogValueFormScreen(this.kind, {this.itemId, super.key});

  final CatalogKind kind;
  final String? itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(catalogItemsProvider(kind));
    final items = state.value;
    final id = itemId;
    final current = items?.where((i) => i.id == id).firstOrNull;
    if (items == null || (id != null && current == null)) {
      return WaitingPage(of: [state]);
    }
    // Built-in labels count too (in the current locale), and so do the other
    // custom values; the repository only checks the customs.
    final taken = {
      for (final i in items)
        if (i.id != id) foldForSearch(catalogLabel(l10n, i)),
    };
    return NameFormPage(
      title: id == null ? l10n.catalogNewValue : l10n.catalogEditValue,
      nameLabel: catalogKindTitle(l10n, kind),
      initialName: current == null ? null : catalogLabel(l10n, current),
      nameError: (name) => taken.contains(foldForSearch(name.trim()))
          ? l10n.validationDuplicate
          : null,
      onSave: (name, _) async {
        final repo = ref.read(catalogRepositoryProvider);
        if (id == null) {
          await repo.createCustom(kind, name);
        } else {
          await repo.rename(id, name);
        }
        if (context.mounted) context.pop();
      },
    );
  }
}
