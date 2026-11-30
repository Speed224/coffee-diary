import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../ui/status_chip.dart';
import '../ui/tokens.dart';
import 'catalog_labels.dart';

/// Read-only positive chips for same-kind catalog [items] (flavor notes), in
/// catalog order.
class CatalogChips extends StatelessWidget {
  /// Shows one chip per item.
  const CatalogChips({required this.items, super.key});

  /// Items of one kind.
  final List<CatalogItem> items;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      spacing: Spacing.s,
      runSpacing: Spacing.xs,
      children: [
        for (final i in sortCatalog(items, l10n))
          StatusChip(label: catalogLabel(l10n, i), tone: StatusTone.positive),
      ],
    );
  }
}
