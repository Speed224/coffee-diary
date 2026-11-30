import 'package:material_ui/material_ui.dart';

import '../../../../core/catalog/catalog_kind.dart';
import '../../../../core/catalog/catalog_labels.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/status_chip.dart';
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
class CoffeeHeader extends StatelessWidget {
  /// Shows [view].
  const CoffeeHeader({required this.view, super.key});

  /// The coffee with its catalog values.
  final CoffeeView view;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final coffee = view.coffee;
    final rows = <(String, String)>[
      if (coffee.roaster != null) (l10n.fieldRoaster, coffee.roaster!),
      for (final kind in _rowKinds)
        if (view.items[kind]?.isNotEmpty ?? false)
          (
            catalogKindTitle(l10n, kind),
            view.items[kind]!.map((i) => catalogLabel(l10n, i)).join(', '),
          ),
      if (coffee.region != null) (l10n.fieldRegion, coffee.region!),
      if (coffee.farm != null) (l10n.fieldFarm, coffee.farm!),
    ];
    final flavors = view.items[CatalogKind.flavor] ?? const [];
    return Padding(
      padding: const EdgeInsets.all(Spacing.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Spacing.s,
        children: [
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
          if (flavors.isNotEmpty)
            Wrap(
              spacing: Spacing.s,
              children: [
                for (final f in flavors)
                  StatusChip(
                    label: catalogLabel(l10n, f),
                    tone: StatusTone.positive,
                  ),
              ],
            ),
          if (coffee.notes != null) Text(coffee.notes!),
        ],
      ),
    );
  }
}
