import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/blend.dart';
import '../../../../core/catalog/catalog_kind.dart';
import '../../../../core/catalog/catalog_labels.dart';
import '../../../../core/catalog/catalog_providers.dart';
import '../../../../core/db/app_database.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/stock/coffee_origins.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/split_bar.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/coffee_origin_labels.dart';
import '../coffee_origins_controller.dart';
import 'coffee_origin_fields.dart';

/// The "Origins" section of the coffee form (R20, RB7-RB10): with two or more
/// origins the split bar, the species mix and the percentage error, then the
/// origin blocks and "Add an origin".
class CoffeeOriginsSection extends ConsumerWidget {
  /// Edits [controller]; [onChanged] runs when the user changed a block
  /// (marks the form dirty).
  const CoffeeOriginsSection({
    required this.controller,
    required this.onChanged,
    super.key,
  });

  /// The blocks.
  final CoffeeOriginsController controller;

  /// Called after the user added or removed a block.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final items = {
      for (final kind in [CatalogKind.origin, CatalogKind.species])
        for (final i
            in ref.watch(catalogItemsProvider(kind)).value ??
                const <CatalogItem>[])
          i.id: i,
    };
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final blocks = controller.blocks;
        final blend = controller.isBlend;
        CatalogItem? itemOf(CoffeeOriginController b, CatalogKind kind) {
          final id = b.idsOf(kind).firstOrNull;
          return id == null ? null : items[id];
        }

        String nameOf(int i) {
          final b = blocks[i];
          final country = itemOf(b, CatalogKind.origin);
          if (country != null) return catalogLabel(l10n, country);
          final region = b.region.text.trim();
          return region.isNotEmpty ? region : l10n.coffeeOriginTitle(i + 1);
        }

        // Shares and hints cover the blocks that will be saved (RB6).
        final filled = [
          for (final (i, b) in blocks.indexed)
            if (!_isEmpty(b)) i,
        ];
        final saved = controller.shares;
        final shareAt = {for (final (n, i) in filled.indexed) i: saved[n]};
        final wholes = blendPercents(saved);
        final hints = {for (final (n, i) in filled.indexed) i: wholes[n]};
        final mix = blend ? _mix(l10n, items, blocks, filled, saved) : null;
        final problem = controller.problem;
        final barParts = [
          for (final i in filled) (label: nameOf(i), value: shareAt[i]!),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Spacing.m,
          children: [
            Text(
              l10n.coffeeOrigins,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (blend && filled.length > 1) ...[
              SplitBar(
                parts: barParts,
                semanticLabel: originsSemantics(l10n, barParts),
              ),
              if (mix != null) Text(mix),
            ],
            if (problem != null)
              Text(
                problem == OriginPercentProblem.over
                    ? l10n.coffeeOriginPercentsOver
                    : l10n.coffeeOriginPercentsNot100,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            // Blocks keep the form invalid while the percentages are wrong.
            FormField<void>(
              validator: (_) => problem == null ? null : '',
              builder: (_) => const SizedBox.shrink(),
            ),
            for (final (i, b) in blocks.indexed)
              CoffeeOriginFields(
                key: ObjectKey(b),
                controller: b,
                index: i,
                showPercent: blend,
                shareHint: hints[i],
                onRemove: blend
                    ? () {
                        controller.remove(i);
                        onChanged();
                      }
                    : null,
              ),
            if (controller.canAdd)
              HandedAlign(
                child: TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text(l10n.coffeeOriginAdd),
                  onPressed: () {
                    controller.add();
                    onChanged();
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  bool _isEmpty(CoffeeOriginController b) =>
      b.percentValue == null &&
      b.region.text.trim().isEmpty &&
      b.altitude.value == null &&
      originKinds.every((k) => b.idsOf(k).isEmpty);

  String? _mix(
    AppLocalizations l10n,
    Map<String, CatalogItem> items,
    List<CoffeeOriginController> blocks,
    List<int> filled,
    List<double> shares,
  ) {
    String? speciesId(int i) =>
        blocks[i].idsOf(CatalogKind.species).firstOrNull;
    final percents = controller.percents;
    final mix = speciesMix([
      for (final (n, i) in filled.indexed)
        (speciesId: speciesId(i), percent: percents[n]),
    ]);
    if (mix.isEmpty) return null;
    return [
      for (final m in mix)
        l10n.brewBlendShare(switch (items[m.speciesId]) {
          final item? => catalogLabel(l10n, item),
          null => l10n.coffeeSpeciesUnknown,
        }, m.percent),
    ].join(' · ');
  }
}
