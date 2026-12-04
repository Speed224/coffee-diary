import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/stock/lots_repository.dart';
import '../../../core/stock/stock_providers.dart';
import '../../../core/ui/record_actions.dart';
import '../../../core/ui/snack.dart';
import '../data/coffees_providers.dart';

/// The menu of a coffee: edit, share (unless the screen shows it already), QR
/// code and delete; [onDeleted] runs after a delete (the detail screen leaves). A
/// delete refused because brews use the coffee says so with [coffeeName] and
/// the brew count (the bag menus keep their "archive the bag" text).
List<EntityAction> coffeeActions(
  BuildContext context,
  WidgetRef ref, {
  required String coffeeId,
  required String coffeeName,
  required int bagCount,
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

/// The menu of a bag: archive or unarchive, delete (a tap edits it).
List<EntityAction> lotActions(BuildContext context, WidgetRef ref, Lot lot) {
  final l10n = context.l10n;
  final repo = ref.read(lotsRepositoryProvider);
  return [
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
