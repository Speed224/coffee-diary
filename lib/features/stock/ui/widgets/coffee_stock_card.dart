import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/catalog/catalog_kind.dart';
import '../../../../core/catalog/catalog_labels.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/photos/photo_providers.dart';
import '../../../../core/stock/coffee_label.dart';
import '../../../../core/ui/capped_list.dart';
import '../../../../core/ui/coffee_label_art.dart';
import '../../../../core/ui/favorite_star.dart';
import '../../../../core/ui/photo_field.dart';
import '../../../../core/ui/photo_thumb.dart';
import '../../../../core/ui/record_actions.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/stock_overview.dart';
import 'coffee_header.dart';
import 'lot_tile.dart';

/// A coffee in the stock list: name, roaster, origin and its active bags.
class CoffeeStockCard extends ConsumerStatefulWidget {
  /// [defaultThreshold] is the settings low-stock default in grams.
  const CoffeeStockCard({
    required this.stock,
    required this.defaultThreshold,
    required this.onTap,
    this.actions = const [],
    this.inUseMessage,
    super.key,
  });

  /// The coffee with its bags.
  final CoffeeStock stock;

  /// Low-stock threshold used by bags without their own.
  final int defaultThreshold;

  /// Opens the detail screen.
  final VoidCallback onTap;

  /// The coffee's menu (three dots and long press).
  final List<EntityAction> actions;

  /// SnackBar text when an action throws `InUseException`.
  final String? inUseMessage;

  @override
  ConsumerState<CoffeeStockCard> createState() => _CoffeeStockCardState();
}

class _CoffeeStockCardState extends ConsumerState<CoffeeStockCard> {
  /// The photo (and width) already sent to the image cache.
  (String, double)? _precached;

  /// Decodes the detail's photo once per path while the card is on screen,
  /// so opening the coffee shows it in the first frame.
  void _precache(String path, File file) {
    final width = CoffeeHeader.photoWidth(context);
    if (_precached == (path, width)) return;
    _precached = (path, width);
    unawaited(PhotoField.precache(context, file, width));
  }

  @override
  Widget build(BuildContext context) {
    final stock = widget.stock;
    final actions = widget.actions;
    final inUseMessage = widget.inUseMessage;
    final l10n = context.l10n;
    final photoPath = stock.view.coffee.photoPath;
    final photo = photoPath == null
        ? null
        : ref.watch(photoStoreProvider).fileOf(photoPath);
    if (photo != null) _precache(photoPath!, photo);
    final theme = Theme.of(context);
    final coffee = stock.view.coffee;
    final origins = stock.view.items[CatalogKind.origin] ?? const [];
    final subtitle = [
      if (coffee.roaster != null) coffee.roaster!,
      for (final o in origins) catalogLabel(l10n, o),
    ].join(' · ');
    final card = Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(
        horizontal: Spacing.m,
        vertical: Spacing.xs,
      ),
      child: InkWell(
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Spacing.s),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                leading: ExcludeSemantics(
                  child: PhotoThumb(
                    file: photo,
                    fallback: CoffeeLabelArt(
                      data: coffeeLabelData(
                        l10n,
                        coffee,
                        origin: origins.firstOrNull,
                      ),
                    ),
                  ),
                ),
                title: coffee.favorite
                    ? Row(
                        spacing: Spacing.xs,
                        children: [
                          Flexible(
                            child: Text(
                              coffee.name,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          FavoriteStar(
                            size: theme.textTheme.titleMedium?.fontSize,
                          ),
                        ],
                      )
                    : Text(coffee.name, style: theme.textTheme.titleMedium),
                subtitle: subtitle.isEmpty ? null : Text(subtitle),
                trailing: actions.isEmpty
                    ? null
                    : RecordActionsButton(
                        actions: actions,
                        inUseMessage: inUseMessage,
                      ),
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
                CappedList(
                  dense: true,
                  itemCount: stock.active.length,
                  itemBuilder: (context, i) {
                    final lot = stock.active[i];
                    return LotTile(
                      stock: lot,
                      threshold: lot.thresholdWith(widget.defaultThreshold),
                      compact: true,
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
    return RecordActions(
      actions: actions,
      inUseMessage: inUseMessage,
      child: card,
    );
  }
}
