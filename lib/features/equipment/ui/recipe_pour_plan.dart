import 'package:material_ui/material_ui.dart';

import '../../../core/brew/pour_grams.dart';
import '../../../core/brew/recipe_plan.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/pour_grams_field.dart';
import '../../../core/ui/reorder_handle.dart';
import '../../../core/ui/times_block.dart';
import '../../../core/ui/tokens.dart';
import 'recipe_plan_controller.dart';

/// The "Pours" section of the recipe form (ADR-0047): the planned grams of
/// the bloom water (when [bloom]) and of each pour in order (when [pours]):
/// add with `+`, remove, drag to reorder, and the planned total.
class RecipePourPlan extends StatelessWidget {
  /// Creates the section over [controller].
  const RecipePourPlan({
    required this.controller,
    required this.bloom,
    required this.pours,
    this.onEdited,
    super.key,
  });

  /// Holds the typed plan.
  final RecipePlanController controller;

  /// Whether the method has a bloom.
  final bool bloom;

  /// Whether the method has pours.
  final bool pours;

  /// Called after a pour is added, removed or moved (typing reaches the
  /// form through `Form.onChanged`; focus and selection are no edit).
  final VoidCallback? onEdited;

  void _edit(VoidCallback change) {
    change();
    onEdited?.call();
  }

  Widget _row(AppLocalizations l10n, int i, int count, RecipeStepEntry e) =>
      Row(
        key: e.key,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Spacing.s,
        children: [
          ReorderHandle(
            index: i,
            label: l10n.pourGramsNumbered(i + 1),
            onMoveUp: i > 0
                ? () => _edit(() => controller.movePour(i, i - 1))
                : null,
            onMoveDown: i < count - 1
                ? () => _edit(() => controller.movePour(i, i + 1))
                : null,
          ),
          Expanded(
            child: PourGramsField(
              controller: e.grams,
              label: l10n.pourGramsNumbered(i + 1),
            ),
          ),
          IconButton(
            tooltip: l10n.commonDelete,
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: () => _edit(() => controller.remove(e)),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final entries = controller.pourEntries;
        final total = controller.toPlan().total;
        return TimesBlock(
          title: l10n.brewPours,
          icon: Icons.water_drop_outlined,
          poursLabel: false,
          bloom: bloom
              ? PourGramsField(
                  controller: controller.bloomEntry().grams,
                  label: l10n.brewBloomPour,
                )
              : null,
          pours: [
            if (pours && entries.isNotEmpty)
              ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorderItem: (from, to) =>
                    _edit(() => controller.movePour(from, to)),
                children: [
                  for (final (i, e) in entries.indexed)
                    Padding(
                      key: e.key,
                      padding: const EdgeInsets.only(bottom: Spacing.s),
                      child: _row(l10n, i, entries.length, e),
                    ),
                ],
              ),
          ],
          poursFooter: pours && entries.length < maxPlannedPours
              ? Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: IconButton(
                    onPressed: () =>
                        _edit(() => controller.add(RecipeStepKind.pour)),
                    icon: const Icon(addIcon),
                    tooltip: l10n.brewAddPour,
                  ),
                )
              : null,
          total: total == null
              ? null
              : TimesRow(
                  label: l10n.recipePlannedTotal,
                  time: l10n.unitGramsDecimal(total),
                  emphasized: true,
                ),
        );
      },
    );
  }
}
