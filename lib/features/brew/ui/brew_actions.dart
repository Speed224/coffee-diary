import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/rating/rating_providers.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/record_actions.dart';
import 'brew_compare_pick.dart';

/// The menu of a brew, shared by the diary rows and the brew detail.
///
/// In the diary: edit, rate (or edit the rating), share, delete. The detail
/// screen ([detail]) shows Rate and Share itself, so its menu is edit,
/// remove rating (when [rated]) and delete; it leaves by itself when the brew
/// disappears.
List<EntityAction> brewActions(
  BuildContext context,
  WidgetRef ref, {
  required String brewId,
  required bool rated,
  bool detail = false,
}) {
  final l10n = context.l10n;
  return [
    EntityAction(
      icon: Icons.edit_outlined,
      label: l10n.brewEdit,
      onSelected: (ctx) => ctx.push(AppRoutes.brewEdit(brewId)),
    ),
    EntityAction(
      icon: brewAgainIcon,
      label: l10n.brewAgain,
      onSelected: (ctx) => ctx.push(AppRoutes.brewAgain(brewId)),
    ),
    EntityAction(
      icon: Icons.compare_arrows,
      label: l10n.brewCompareWith,
      onSelected: (ctx) => pickCompareBrew(ctx, ref, brewId),
    ),
    if (!detail) ...[
      // Pencil = edit, star = rate (the first rating).
      EntityAction(
        icon: rated ? Icons.edit_outlined : rateIcon,
        label: rated ? l10n.ratingEdit : l10n.ratingRate,
        onSelected: (ctx) => ctx.push(AppRoutes.brewRate(brewId)),
      ),
      EntityAction(
        icon: Icons.share_outlined,
        label: l10n.shareCardAction,
        onSelected: (ctx) => ctx.push(AppRoutes.brewShare(brewId)),
      ),
    ],
    if (detail && rated)
      EntityAction(
        icon: Icons.remove_circle_outline,
        label: l10n.ratingRemove,
        confirm: EntityConfirm(
          title: l10n.ratingRemoveTitle,
          confirmLabel: l10n.ratingRemove,
          destructive: true,
        ),
        onSelected: (_) => ref.read(ratingsRepositoryProvider).delete(brewId),
      ),
    EntityAction(
      icon: Icons.delete_outline,
      label: l10n.commonDelete,
      confirm: EntityConfirm(
        title: l10n.brewDeleteTitle,
        message: l10n.brewDeleteMessage,
        confirmLabel: l10n.commonDelete,
        destructive: true,
      ),
      onSelected: (_) => ref.read(brewsRepositoryProvider).delete(brewId),
    ),
  ];
}
