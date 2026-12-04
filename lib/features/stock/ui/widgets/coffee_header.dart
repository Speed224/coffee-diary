import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router.dart';
import '../../../../core/catalog/catalog_chips.dart';
import '../../../../core/catalog/catalog_kind.dart';
import '../../../../core/catalog/catalog_labels.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/photos/photo_providers.dart';
import '../../../../core/stock/altitude.dart';
import '../../../../core/stock/altitude_label.dart';
import '../../../../core/stock/coffee_label.dart';
import '../../../../core/ui/coffee_label_art.dart';
import '../../../../core/ui/photo_field.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/coffees_repository.dart';

/// Catalog kinds listed as plain rows, in display order.
const _rowKinds = [
  CatalogKind.origin,
  CatalogKind.process,
  CatalogKind.roastLevel,
  CatalogKind.variety,
];

/// What the coffee is: roaster, name, origin details, flavors and notes.
class CoffeeHeader extends ConsumerWidget {
  /// Shows [view].
  const CoffeeHeader({required this.view, super.key});

  /// The coffee with its catalog values.
  final CoffeeView view;

  /// Width of the header photo on a full-width screen.
  static double photoWidth(BuildContext context) =>
      MediaQuery.sizeOf(context).width - 2 * Spacing.m;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final coffee = view.coffee;
    final altitude = Altitude.of(coffee.altitudeMinM, coffee.altitudeMaxM);
    final rows = <(String, String)>[
      if (coffee.roaster != null) (l10n.fieldRoaster, coffee.roaster!),
      for (final kind in _rowKinds)
        if (view.items[kind]?.isNotEmpty ?? false)
          (
            catalogKindTitle(l10n, kind),
            view.items[kind]!.map((i) => catalogLabel(l10n, i)).join(', '),
          ),
      if (coffee.region != null) (l10n.fieldRegion, coffee.region!),
      if (altitude != null) (l10n.fieldAltitude, altitudeLabel(l10n, altitude)),
      if (coffee.farm != null) (l10n.fieldFarm, coffee.farm!),
    ];
    final photoPath = coffee.photoPath;
    final file = photoPath == null
        ? null
        : ref.watch(photoStoreProvider).fileOf(photoPath);
    final photo = file != null && file.existsSync() ? file : null;
    final flavors = view.items[CatalogKind.flavor] ?? const [];
    return Padding(
      padding: const EdgeInsets.all(Spacing.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Spacing.s,
        children: [
          // A coffee without a usable photo shows its generated label.
          PhotoField(
            file: photo,
            addLabel: l10n.photoAdd,
            semanticLabel: photo == null
                ? l10n.coffeeLabelSemantics(coffee.name)
                : l10n.photoSemantic,
            onTap: photo == null
                ? null
                : () => context.push(AppRoutes.photo, extra: photo.path),
            fallback: CoffeeLabelArt(
              data: coffeeLabelData(
                l10n,
                coffee,
                origin: view.items[CatalogKind.origin]?.firstOrNull,
              ),
            ),
          ),
          Text(coffee.name, style: theme.textTheme.headlineSmall),
          for (final (label, value) in rows)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  TextSpan(text: value),
                ],
              ),
            ),
          if (flavors.isNotEmpty) CatalogChips(items: flavors),
          if (coffee.notes != null) Text(coffee.notes!),
        ],
      ),
    );
  }
}
