import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router.dart';
import '../../../../core/brew/blend.dart';
import '../../../../core/catalog/catalog_chips.dart';
import '../../../../core/catalog/catalog_kind.dart';
import '../../../../core/catalog/catalog_labels.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/photos/photo_providers.dart';
import '../../../../core/stock/altitude_label.dart';
import '../../../../core/stock/coffee_label.dart';
import '../../../../core/ui/coffee_label_art.dart';
import '../../../../core/ui/photo_field.dart';
import '../../../../core/ui/split_bar.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/coffee_origin_labels.dart';
import '../../data/coffees_repository.dart';

/// The rows of one origin (species, country, process, varieties, region,
/// altitude), blanks left out.
///
/// [afterProcess] is a coffee row a single origin shows between process and
/// varieties (the roast level), keeping today's order.
List<(String, String)> _originRows(
  AppLocalizations l10n,
  CoffeeOriginView o, {
  (String, String)? afterProcess,
}) {
  String? text(CatalogKind kind) {
    final items = o.items[kind];
    return items == null || items.isEmpty
        ? null
        : items.map((i) => catalogLabel(l10n, i)).join(', ');
  }

  final altitude = o.altitude;
  return [
    for (final kind in originKinds) ...[
      if (text(kind) case final value?) (catalogKindTitle(l10n, kind), value),
      if (kind == CatalogKind.process) ?afterProcess,
    ],
    if (o.origin.region != null) (l10n.fieldRegion, o.origin.region!),
    if (altitude != null) (l10n.fieldAltitude, altitudeLabel(l10n, altitude)),
  ];
}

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
    final roast = view.items[CatalogKind.roastLevel];
    final roastRow = roast == null || roast.isEmpty
        ? null
        : (
            catalogKindTitle(l10n, CatalogKind.roastLevel),
            roast.map((i) => catalogLabel(l10n, i)).join(', '),
          );
    // A single origin lists its values among the coffee's own rows; a blend
    // lists them per origin under the bar (RB11).
    final rows = <(String, String)>[
      if (coffee.roaster != null) (l10n.fieldRoaster, coffee.roaster!),
      if (!view.isBlend && view.origins.isNotEmpty)
        ..._originRows(l10n, view.origins.first, afterProcess: roastRow)
      else
        ?roastRow,
      if (coffee.farm != null) (l10n.fieldFarm, coffee.farm!),
    ];
    final mix = view.isBlend ? speciesMixText(l10n, view) : null;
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
                origin: view
                    .origins
                    .firstOrNull
                    ?.items[CatalogKind.origin]
                    ?.firstOrNull,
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
          if (view.isBlend) ...[
            SplitBar(
              parts: originBarParts(l10n, view),
              semanticLabel: originsSemantics(l10n, originBarParts(l10n, view)),
            ),
            if (mix != null) Text(mix),
            for (final (i, o) in view.origins.indexed)
              _OriginGroup(
                title: l10n.coffeeOriginTitle(i + 1),
                percent: blendPercents(view.shares)[i],
                rows: _originRows(l10n, o),
              ),
          ],
          if (flavors.isNotEmpty) CatalogChips(items: flavors),
          if (coffee.notes != null) Text(coffee.notes!),
        ],
      ),
    );
  }
}

/// One origin of a blend on the detail: "Origin 1 · 70 %", then its rows.
class _OriginGroup extends StatelessWidget {
  const _OriginGroup({
    required this.title,
    required this.percent,
    required this.rows,
  });

  final String title;
  final int percent;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          // "{title} · {percent} %": the part value format, title as text.
          context.l10n.brewBlendPartValue(title, percent),
          style: theme.textTheme.titleSmall,
        ),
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
      ],
    );
  }
}
