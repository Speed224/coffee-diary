import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/stock/depletion.dart';
import '../../../core/stock/depletion_prompt.dart';
import '../../../core/stock/lots_repository.dart';
import '../../../core/stock/stock_math.dart';
import '../../../core/stock/stock_providers.dart';
import '../../../core/ui/record_actions.dart';
import '../../../core/ui/snack.dart';
import '../../../core/utils/numbers.dart';
import '../data/coffees_providers.dart';
import 'widgets/remove_grams_sheet.dart';

/// The menu of a coffee: edit, share (unless the screen shows it already), QR
/// code and delete; [onDeleted] runs after a delete (the detail screen leaves). A
/// delete refused because brews use the coffee says so with [coffeeName] and
/// the brew count (the bag menus keep their "archive the bag" text).
/// "Remove grams" is offered when [activeBags] is not empty; with several the
/// sheet asks which bag (R17).
List<EntityAction> coffeeActions(
  BuildContext context,
  WidgetRef ref, {
  required String coffeeId,
  required String coffeeName,
  required int bagCount,
  List<LotStock> activeBags = const [],
  bool share = true,
  VoidCallback? onDeleted,
}) {
  final l10n = context.l10n;
  return [
    EntityAction(
      icon: Icons.edit_outlined,
      label: l10n.coffeeEdit,
      onSelected: (ctx) => ctx.push(AppRoutes.coffeeEdit(coffeeId)),
    ),
    if (activeBags.isNotEmpty)
      removeGramsAction(
        l10n,
        ref,
        bags: activeBags,
        initialLotId: activeBags.first.lot.id,
      ),
    if (share)
      EntityAction(
        icon: Icons.share_outlined,
        label: l10n.shareCardAction,
        onSelected: (ctx) => ctx.push(AppRoutes.coffeeShare(coffeeId)),
      ),
    EntityAction(
      icon: Icons.qr_code_2,
      label: l10n.coffeeQrAction,
      onSelected: (ctx) => ctx.push(AppRoutes.coffeeQr(coffeeId)),
    ),
    EntityAction(
      icon: Icons.delete_outline,
      label: l10n.coffeeDelete,
      confirm: EntityConfirm(
        title: l10n.coffeeDeleteTitle,
        message: l10n.coffeeDeleteMessage(bagCount),
        confirmLabel: l10n.coffeeDelete,
        destructive: true,
      ),
      onSelected: (ctx) async {
        final messenger = ScaffoldMessenger.of(ctx);
        try {
          await ref.read(coffeesRepositoryProvider).delete(coffeeId);
        } on CoffeeInUseException catch (e) {
          snackOn(messenger, l10n.coffeeInUseError(coffeeName, e.brewCount));
          return;
        }
        onDeleted?.call();
      },
    ),
  ];
}

/// The "Remove grams" menu entry of one bag or of a coffee's [bags].
EntityAction removeGramsAction(
  AppLocalizations l10n,
  WidgetRef ref, {
  required List<LotStock> bags,
  required String initialLotId,
}) => EntityAction(
  icon: Icons.remove_circle_outline,
  label: l10n.lotRemoveGrams,
  onSelected: (ctx) =>
      removeGrams(ctx, ref, bags: bags, initialLotId: initialLotId),
);

/// Asks for the grams, takes them out of the chosen bag and follows up
/// (ADR-0054): the depletion check runs around the write, and one SnackBar
/// ("18 g removed", plus "bag finished and archived" when it was) offers Undo.
/// Dismissing the sheet writes nothing.
Future<void> removeGrams(
  BuildContext context,
  WidgetRef ref, {
  required List<LotStock> bags,
  required String initialLotId,
}) async {
  final repo = ref.read(lotsRepositoryProvider);
  final depletion = ref.read(depletionServiceProvider);
  final l10n = context.l10n;
  final locale = Localizations.localeOf(context).toString();
  final input = await showRemoveGramsSheet(
    context,
    bags: bags,
    initialLotId: initialLotId,
  );
  if (input == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  late LotWithdrawal row;
  final DepletionResult result;
  try {
    result = await depletion.track({input.lotId}, () async {
      row = await repo.removeGrams(
        input.lotId,
        input.grams,
        reason: input.reason,
      );
    });
  } on Exception {
    snackOn(messenger, l10n.commonSaveError);
    return;
  } on ArgumentError {
    // A value the repository's rule refuses (RangeError included).
    snackOn(messenger, l10n.commonSaveError);
    return;
  }
  if (!context.mounted) return;
  final grams = formatFieldDecimal(locale, input.grams);
  await resolveDepletion(
    context,
    ref,
    result,
    message: (archived) => archived == 0
        ? l10n.lotGramsRemoved(grams)
        : l10n.lotGramsRemovedArchived(grams),
    undo: () async {
      await repo.deleteWithdrawal(row.id);
    },
  );
}

/// The menu of a bag: remove grams, archive or unarchive, delete (a tap edits
/// it).
List<EntityAction> lotActions(
  BuildContext context,
  WidgetRef ref,
  LotStock stock,
) {
  final l10n = context.l10n;
  final repo = ref.read(lotsRepositoryProvider);
  final lot = stock.lot;
  return [
    removeGramsAction(l10n, ref, bags: [stock], initialLotId: lot.id),
    archiveAction(
      archived: lot.archived,
      l10n: l10n,
      archiveLabel: l10n.lotArchive,
      unarchiveLabel: l10n.lotUnarchive,
      onToggle: () => repo.setArchived(lot.id, !lot.archived),
    ),
    EntityAction(
      icon: Icons.delete_outline,
      label: l10n.lotDelete,
      confirm: EntityConfirm(
        title: l10n.lotDeleteTitle,
        message: l10n.lotDeleteMessage,
        confirmLabel: l10n.lotDelete,
        destructive: true,
      ),
      onSelected: (_) => repo.delete(lot.id),
    ),
  ];
}
