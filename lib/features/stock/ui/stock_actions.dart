import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/stock/stock_providers.dart';
import '../../../core/ui/record_actions.dart';
import '../data/coffees_providers.dart';

/// The menu of a coffee: edit, share (unless the screen shows it already) and
/// delete; [onDeleted] runs after a delete (the detail screen leaves).
List<EntityAction> coffeeActions(
  BuildContext context,
  WidgetRef ref, {
  required String coffeeId,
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
      icon: Icons.delete_outline,
      label: l10n.coffeeDelete,
      confirm: EntityConfirm(
        title: l10n.coffeeDeleteTitle,
        message: l10n.coffeeDeleteMessage(bagCount),
        confirmLabel: l10n.coffeeDelete,
        destructive: true,
      ),
      onSelected: (_) async {
        await ref.read(coffeesRepositoryProvider).delete(coffeeId);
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
    EntityAction(
      icon: lot.archived ? Icons.unarchive_outlined : Icons.archive_outlined,
      label: lot.archived ? l10n.lotUnarchive : l10n.lotArchive,
      onSelected: (_) => repo.setArchived(lot.id, !lot.archived),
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
