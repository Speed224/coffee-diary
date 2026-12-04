import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router.dart';
import '../../../../core/equipment/brew_method_config.dart';
import '../../../../core/equipment/method_icon_view.dart';
import '../../../../core/equipment/method_labels.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/stock/stock_providers.dart';
import '../../../../core/ui/capped_list.dart';
import '../../../../core/ui/record_actions.dart';
import '../../../../core/ui/section_header.dart';
import '../../../../core/ui/snack.dart';
import '../../../../core/utils/numbers.dart';
import '../../data/bag_history.dart';
import 'bag_history_tile.dart';

/// The "History" section of a bag (R17): its brews and removals, newest
/// first. Hidden while empty. Read-only: nothing here marks a form dirty.
class BagHistorySection extends ConsumerWidget {
  /// Creates the section for bag [lotId].
  const BagHistorySection({required this.lotId, super.key});

  /// The bag.
  final String lotId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(bagHistoryProvider(lotId)).value;
    if (entries == null || entries.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(l10n.lotHistory),
        CappedList(
          itemCount: entries.length,
          itemBuilder: (context, i) {
            final e = entries[i];
            final grams = formatFieldDecimal(locale, e.grams);
            final brew = e.brewEntry;
            if (brew != null) {
              return BagHistoryTile(
                leading: MethodIconView(brew.method.methodIcon),
                title: [
                  methodLabel(l10n, brew.method),
                  l10n.unitGramsDecimal(e.grams),
                ].join(' · '),
                at: e.at,
                onTap: () => context.push(AppRoutes.brew(brew.brew.id)),
              );
            }
            final removal = e.withdrawal!;
            final reason = removal.reason;
            return BagHistoryTile(
              leading: const Icon(Icons.remove_circle_outline),
              title: reason == null
                  ? l10n.lotHistoryRemoved(grams)
                  : l10n.lotHistoryRemovedReason(grams, reason),
              at: e.at,
              actions: [
                EntityAction(
                  icon: Icons.delete_outline,
                  label: l10n.commonDelete,
                  onSelected: (ctx) => _delete(ctx, ref, removal.id),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  /// Deletes removal [id] without asking; Undo puts the same row back.
  Future<void> _delete(BuildContext context, WidgetRef ref, String id) async {
    final repo = ref.read(lotsRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    try {
      final row = await repo.deleteWithdrawal(id);
      if (row == null) return;
      snackOn(
        messenger,
        l10n.lotGramsBack(formatFieldDecimal(locale, row.grams)),
        action: SnackBarAction(
          label: l10n.commonUndo,
          onPressed: () async {
            try {
              await repo.restoreWithdrawal(row);
            } on Exception {
              snackOn(messenger, l10n.commonSaveError);
            }
          },
        ),
      );
    } on Exception {
      snackOn(messenger, l10n.commonSaveError);
    }
  }
}
