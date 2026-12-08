import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/brew/brew_labels.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/equipment/brew_method_config.dart';
import '../../../core/equipment/method_icon_view.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/snack.dart';

/// "Compare with…": lists the other brews (the same coffee first), then opens
/// the compare screen with [brewId] on the left. Says so when there is no
/// other brew.
Future<void> pickCompareBrew(
  BuildContext context,
  WidgetRef ref,
  String brewId,
) async {
  final l10n = context.l10n;
  final locale = Localizations.localeOf(context).toString();
  final diary = await ref.read(diaryProvider.future);
  if (!context.mounted) return;
  final source = diary.where((e) => e.brew.id == brewId).firstOrNull;
  final coffeeIds = source?.coffeeIds ?? const <String>{};
  bool same(BrewEntry e) =>
      coffeeIds.isNotEmpty &&
      e.coffeeIds.length == coffeeIds.length &&
      e.coffeeIds.containsAll(coffeeIds);
  final others = [
    for (final e in diary)
      if (e.brew.id != brewId) e,
  ];
  if (others.isEmpty) {
    snack(context, l10n.brewCompareNone);
    return;
  }
  final options = [...others.where(same), ...others.where((e) => !same(e))];
  String date(BrewEntry e) =>
      DateFormat.yMMMd(locale).add_Hm().format(e.brew.brewedAt.toLocal());
  final picked = await showPickSheet<BrewEntry>(
    context: context,
    title: l10n.brewCompareWith,
    options: options,
    // The date is in the label so the search finds a brew by day.
    labelOf: (e) => '${brewTitle(l10n, e)} · ${date(e)}',
    subtitleOf: (e) => brewSubtitle(l10n, locale, e),
    groupOf: (e) =>
        same(e) ? l10n.brewCompareSameCoffee : l10n.brewCompareOther,
    leadingOf: (e) => MethodIconView(e.method.methodIcon),
    searchable: true,
  );
  if (picked == null || !context.mounted) return;
  await context.push(AppRoutes.brewCompare(brewId, picked.value.brew.id));
}
