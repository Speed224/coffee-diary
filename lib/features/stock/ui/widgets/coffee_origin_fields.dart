import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/catalog/catalog_field.dart';
import '../../../../core/catalog/catalog_kind.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/settings/settings_providers.dart';
import '../../../../core/stock/altitude.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/number_field.dart';
import '../../../../core/ui/split_bar.dart';
import '../../../../core/ui/theme.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/numbers.dart';
import 'altitude_fields.dart';

/// The typed state of one origin block of the coffee form (R20, ADR-0060):
/// its catalog choices, region, altitude and percentage.
///
/// It notifies when a catalog choice changes (text controllers notify on
/// their own), so the form can mark itself dirty.
class CoffeeOriginController extends ChangeNotifier {
  /// Starts from the given values; [itemIds] only needs the origin kinds.
  CoffeeOriginController({
    String? region,
    Altitude? altitude,
    int? percent,
    Map<CatalogKind, List<String>> itemIds = const {},
  }) : region = TextEditingController(text: region),
       altitude = AltitudeController(altitude),
       percent = TextEditingController(text: percent?.toString() ?? ''),
       _ids = {
         for (final kind in originKinds) kind: [...?itemIds[kind]],
       };

  /// Region inside the country.
  final TextEditingController region;

  /// Altitude fields.
  final AltitudeController altitude;

  /// The typed percentage text (empty = equal share of the rest).
  final TextEditingController percent;

  final Map<CatalogKind, List<String>> _ids;

  /// The chosen catalog ids of an origin [kind].
  List<String> idsOf(CatalogKind kind) => _ids[kind]!;

  /// Replaces the choices of [kind].
  void setIds(CatalogKind kind, List<String> ids) {
    _ids[kind] = ids;
    notifyListeners();
  }

  /// The percentage typed, or null when empty.
  int? get percentValue => parseDecimal(percent.text)?.round();

  /// Frees the text controllers.
  @override
  void dispose() {
    region.dispose();
    altitude.dispose();
    percent.dispose();
    super.dispose();
  }
}

/// One origin of a coffee in the form: a card with the colour dot (when the
/// coffee is a blend), the country, the percentage and a remove button; under
/// it chips for species, process and varieties, then region and altitude.
///
/// The percentage and the dot show only with [showPercent] (two or more
/// origins); [onRemove] is null for the only block.
class CoffeeOriginFields extends ConsumerWidget {
  /// Edits [controller] as origin number [index] (0-based).
  const CoffeeOriginFields({
    required this.controller,
    required this.index,
    required this.showPercent,
    this.shareHint,
    this.onRemove,
    super.key,
  });

  /// The state of this block.
  final CoffeeOriginController controller;

  /// 0-based position; the title says index + 1.
  final int index;

  /// Whether this coffee has two or more origins: dot and percentage show.
  final bool showPercent;

  /// The effective share (whole %) shown in the empty percentage field.
  final int? shareHint;

  /// Removes this block; null hides the button.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final leftHand = ref.watch(handednessProvider).leftSide;
    final colors = AppTheme.colorsOf(context).splitColors;
    final remove = onRemove == null
        ? null
        : IconButton(
            icon: const Icon(Icons.remove_circle_outline),
            tooltip: l10n.coffeeOriginRemove,
            constraints: const BoxConstraints(
              minWidth: Sizes.minTouch,
              minHeight: Sizes.minTouch,
            ),
            onPressed: onRemove,
          );
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        Widget chip(CatalogKind kind) => CatalogField(
          kind: kind,
          style: kind == CatalogKind.species
              ? CatalogFieldStyle.inkChip
              : CatalogFieldStyle.chip,
          selectedIds: controller.idsOf(kind),
          onChanged: (ids) => controller.setIds(kind, ids),
        );
        return Semantics(
          container: true,
          label: l10n.coffeeOriginTitle(index + 1),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(Spacing.m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Spacing.m,
                children: [
                  // Physical order: the remove button sits on the hand's side.
                  Row(
                    textDirection: TextDirection.ltr,
                    spacing: Spacing.s,
                    children: [
                      if (leftHand) ?remove,
                      Expanded(
                        child: Directionality(
                          textDirection: Directionality.of(context),
                          child: Row(
                            spacing: Spacing.s,
                            children: [
                              if (showPercent)
                                Container(
                                  width: SplitBar.swatch,
                                  height: SplitBar.swatch,
                                  decoration: BoxDecoration(
                                    color: colors[index % colors.length],
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              Expanded(
                                child: CatalogField(
                                  kind: CatalogKind.origin,
                                  selectedIds: controller.idsOf(
                                    CatalogKind.origin,
                                  ),
                                  onChanged: (ids) => controller.setIds(
                                    CatalogKind.origin,
                                    ids,
                                  ),
                                ),
                              ),
                              if (showPercent)
                                SizedBox(
                                  width: Sizes.percentField,
                                  child: NumberField(
                                    label: l10n.coffeeOriginPercent,
                                    controller: controller.percent,
                                    min: 1,
                                    max: 100,
                                    suffixText: l10n.unitPercentSuffix,
                                    hintText: shareHint == null
                                        ? null
                                        : l10n.coffeeOriginShareHint(
                                            shareHint!,
                                          ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (!leftHand) ?remove,
                    ],
                  ),
                  Wrap(
                    spacing: Spacing.s,
                    runSpacing: Spacing.xs,
                    children: [
                      for (final kind in originKinds)
                        if (kind != CatalogKind.origin) chip(kind),
                    ],
                  ),
                  TextFormField(
                    controller: controller.region,
                    decoration: InputDecoration(labelText: l10n.fieldRegion),
                    textCapitalization: TextCapitalization.words,
                  ),
                  AltitudeFields(controller: controller.altitude),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
