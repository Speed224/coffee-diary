import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/blend.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/stock/lot_field.dart';
import '../../../../core/stock/stock_providers.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/number_field.dart';
import '../../../../core/ui/split_bar.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/numbers.dart';
import '../brew_blend_controller.dart';

/// The bags of a brew in the form (R20, BL7-BL12): one bag looks like the
/// old single picker; from two on the split bar with its legend, one bag row
/// with its Grammi field each, and the add button.
///
/// [stored] are the grams the edited brew already took per bag (so a bag's
/// helper does not count them twice).
class BrewBlendFields extends ConsumerWidget {
  /// Creates the fields for [controller]; [onChanged] runs on every change a
  /// user makes (marks the form dirty).
  const BrewBlendFields({
    required this.controller,
    required this.onChanged,
    this.stored = const {},
    super.key,
  });

  /// Width of a row's Grams field.
  static const double gramsWidth = 96;

  /// The rows.
  final BrewBlendController controller;

  /// Called after the user changed the bags.
  final VoidCallback onChanged;

  /// Grams the edited brew took from each bag, by bag id.
  final Map<String, double> stored;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final choices = ref.watch(lotChoicesProvider).value ?? const [];
    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.dose]),
      builder: (context, _) {
        final rows = controller.rows;
        final blend = controller.isBlend;
        final used = {for (final r in rows) r.lotId};
        final dose = parseDecimal(controller.dose.text);
        double? gramsOf(BlendRow r) =>
            blend ? parseDecimal(r.grams.text) : dose;
        final names = {for (final c in choices) c.stock.lot.id: c.coffee};
        final bar = blend
            ? [
                for (final c in blendByCoffee([
                  for (final r in rows)
                    if (names[r.lotId] case final coffee?)
                      (
                        coffeeId: coffee.id,
                        name: coffee.name,
                        grams: gramsOf(r),
                      ),
                ]))
                  (label: c.name, value: c.grams),
              ]
            : const <({String label, double value})>[];
        final canAdd =
            rows.isNotEmpty &&
            rows.length < maxBlendParts &&
            choices.any(
              (c) => !c.stock.lot.archived && !used.contains(c.stock.lot.id),
            );
        Widget lotField(int? i) {
          final row = i == null ? null : rows[i];
          return LotField(
            selectedId: row?.lotId,
            grams: row == null ? null : gramsOf(row),
            counted: stored[row?.lotId] ?? 0,
            hiddenIds: {
              for (final r in rows)
                if (r != row) r.lotId,
            },
            allowNone: !blend,
            clearTooltip: blend ? l10n.brewBlendRemove : null,
            onChanged: (id) {
              if (i == null) {
                controller.setSingle(id);
              } else if (id == null) {
                blend ? controller.remove(i) : controller.setSingle(null);
              } else if (blend) {
                controller.replace(i, id);
              } else {
                controller.setSingle(id);
              }
              onChanged();
            },
          );
        }

        return Column(
          spacing: Spacing.m,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (bar.length > 1) SplitBar(parts: bar),
            if (rows.isEmpty) lotField(null),
            for (var i = 0; i < rows.length; i++)
              // The bag row and, in a blend, its compact Grams field side by
              // side, top-aligned (the chips wrap in the remaining width).
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Spacing.s,
                children: [
                  Expanded(child: lotField(i)),
                  if (blend)
                    SizedBox(
                      width: gramsWidth,
                      child: NumberField(
                        key: ObjectKey(rows[i]),
                        label: l10n.brewBlendGrams,
                        controller: rows[i].grams,
                        decimals: 1,
                        min: 1,
                        max: 1000,
                        required: true,
                        autofocus: rows[i].autofocus,
                        suffixText: l10n.unitGramsSuffix,
                      ),
                    ),
                ],
              ),
            if (canAdd)
              HandedAlign(
                child: TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text(l10n.brewBlendAdd),
                  onPressed: () async {
                    final picked = await showLotSheet(
                      context,
                      ref,
                      hiddenIds: used,
                      allowNone: false,
                    );
                    final id = picked?.lotId;
                    if (id == null || !context.mounted) return;
                    controller.add(id);
                    onChanged();
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
