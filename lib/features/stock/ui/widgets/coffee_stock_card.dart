import 'package:material_ui/material_ui.dart';

import '../../../../core/catalog/catalog_kind.dart';
import '../../../../core/catalog/catalog_labels.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/stock_overview.dart';
import 'lot_tile.dart';

/// A coffee in the stock list: name, roaster, origin and its active bags.
class CoffeeStockCard extends StatelessWidget {
  /// [defaultThreshold] is the settings low-stock default in grams.
  const CoffeeStockCard({
    required this.stock,
    required this.defaultThreshold,
    required this.onTap,
    super.key,
  });

  /// The coffee with its bags.
  final CoffeeStock stock;

  /// Low-stock threshold used by bags without their own.
  final int defaultThreshold;

  /// Opens the detail screen.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final coffee = stock.view.coffee;
    final origins = stock.view.items[CatalogKind.origin] ?? const [];
    final subtitle = [
      if (coffee.roaster != null) coffee.roaster!,
      for (final o in origins) catalogLabel(l10n, o),
    ].join(' · ');
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(
        horizontal: Spacing.m,
        vertical: Spacing.xs,
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Spacing.s),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                title: Text(coffee.name, style: theme.textTheme.titleMedium),
                subtitle: subtitle.isEmpty ? null : Text(subtitle),
              ),
              if (stock.active.isEmpty)
                ListTile(
                  dense: true,
                  title: Text(
                    l10n.stockCoffeeNoBags,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                for (final lot in stock.active)
                  LotTile(
                    stock: lot,
                    threshold: lot.thresholdWith(defaultThreshold),
                    compact: true,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
