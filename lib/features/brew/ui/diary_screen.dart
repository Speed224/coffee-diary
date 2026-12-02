import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/brew/brew_labels.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/equipment/brew_method_config.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/entity_list_page.dart';
import '../../../core/ui/status_chip.dart';

/// Brew diary tab: every brew, newest first, grouped by local day.
class DiaryScreen extends ConsumerWidget {
  const DiaryScreen({super.key});

  EntityRow _row(BuildContext context, WidgetRef ref, BrewEntry e) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final id = e.brew.id;
    return EntityRow(
      id: id,
      icon: methodIconData(e.method.methodIcon),
      title: brewTitle(l10n, e),
      subtitle: brewSubtitle(l10n, locale, e),
      // The water name ends it: one line, so rows keep one height.
      subtitleOneLine: true,
      onTap: () => context.push(AppRoutes.brew(id)),
      trailing: switch (e.rating) {
        final rating? => StatusChip(
          label: l10n.ratingScoreOutOf(rating.overall),
          tone: StatusTone.neutral,
        ),
        null => IconButton(
          icon: const Icon(Icons.star_outline),
          tooltip: l10n.ratingRate,
          onPressed: () => context.push(AppRoutes.brewRate(id)),
        ),
      },
      actions: [
        EntityAction(
          icon: Icons.edit_outlined,
          label: l10n.brewEdit,
          onSelected: (ctx) => ctx.push(AppRoutes.brewEdit(id)),
        ),
        EntityAction(
          icon: Icons.star_outline,
          label: e.rating == null ? l10n.ratingRate : l10n.ratingEdit,
          onSelected: (ctx) => ctx.push(AppRoutes.brewRate(id)),
        ),
        EntityAction(
          icon: Icons.share_outlined,
          label: l10n.shareCardAction,
          onSelected: (ctx) => ctx.push(AppRoutes.brewShare(id)),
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
          onSelected: (_) => ref.read(brewsRepositoryProvider).delete(id),
        ),
      ],
    );
  }

  /// One section per local day; [entries] arrive newest first.
  List<EntitySection> _sections(
    BuildContext context,
    WidgetRef ref,
    List<BrewEntry> entries,
  ) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final days = <DateTime, List<EntityRow>>{};
    for (final e in entries) {
      final at = e.brew.brewedAt.toLocal();
      final day = DateTime(at.year, at.month, at.day);
      (days[day] ??= []).add(_row(context, ref, e));
    }
    return [
      for (final MapEntry(:key, :value) in days.entries)
        EntitySection(title: diaryDayLabel(l10n, locale, key), rows: value),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final diary = ref.watch(diaryProvider);
    return EntityListPage(
      title: l10n.navDiary,
      sections: diary.value == null
          ? null
          : _sections(context, ref, diary.value!),
      failed: diary.hasError && !diary.hasValue,
      emptyIcon: Icons.menu_book_outlined,
      emptyTitle: l10n.diaryEmptyTitle,
      emptyMessage: l10n.diaryEmptyMessage,
    );
  }
}
