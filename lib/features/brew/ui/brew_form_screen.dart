import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/brew/brew_defaults.dart';
import '../../../core/brew/brew_labels.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/brew/dial_in.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/stock/stock_providers.dart';
import '../data/suggestions_providers.dart';
import 'brew_form.dart';
import 'suggestions/suggestion_text.dart';

/// Logs a new brew, edits brew [brewId] (spec m4 §3.3), or starts a new one
/// from brew [fromBrewId] ("Brew again", R19); with [suggest] the one change
/// the Suggestions page proposed is applied to the copied values (R22).
///
/// This wrapper waits for everything the form starts from and picks the
/// defaults (B2); the form itself reads them once.
class BrewFormScreen extends ConsumerWidget {
  const BrewFormScreen({
    this.brewId,
    this.fromBrewId,
    this.suggest = false,
    super.key,
  });

  final String? brewId;

  /// The brew a new one copies its values from.
  final String? fromBrewId;

  /// Apply the suggested change to the copied values.
  final bool suggest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = brewId;
    final from = id == null ? fromBrewId : null;
    final watched = id ?? from;
    if (watched != null) {
      ref.listen(brewEntryProvider(watched), (_, next) {
        if (next.hasValue && next.value == null) leaveMissing(context);
      });
    }
    final methods = ref.watch(brewMethodsProvider).value;
    final lastUsed = ref.watch(methodLastUsedProvider).value;
    final choices = ref.watch(lotChoicesProvider).value;
    final loaded = watched == null
        ? null
        : ref.watch(brewEntryProvider(watched)).value;
    final entry = id == null ? null : loaded;
    final source = from == null ? null : loaded;
    final recipes = ref.watch(recipesProvider).value;
    final waters = ref.watch(watersProvider).value;
    final diary = id == null
        ? ref.watch(diaryProvider).value
        : const <BrewEntry>[];
    final suggestKey = suggest && source != null
        ? suggestionKey(source.coffeeIds, source.method.id)
        : null;
    final suggested = suggestKey == null
        ? null
        : ref.watch(suggestionPageProvider(suggestKey));
    final flavorsLoaded =
        suggestKey == null || ref.watch(flavorKeysByBrewProvider).hasValue;
    if (!flavorsLoaded ||
        (suggestKey != null && (suggested == null || !suggested.hasValue)) ||
        methods == null ||
        methods.isEmpty ||
        lastUsed == null ||
        choices == null ||
        diary == null ||
        waters == null ||
        (watched != null && loaded == null) ||
        (from != null && recipes == null)) {
      return Scaffold(appBar: AppBar());
    }
    final sorted = sortMethods(methods, l10n, lastUsed: lastUsed);
    final defaults = chooseBrewDefaults(
      sortedMethods: sorted,
      lastLotId: diary.firstOrNull?.parts.firstOrNull?.lot.id,
      choices: choices,
      lastWaterId: diary.firstOrNull?.brew.waterId,
      waters: waters,
    );
    if (source != null) {
      final start = brewAgainStart(source, choices, recipes ?? const []);
      var values = start.values;
      String? change;
      final page = suggested?.value;
      final s = page?.suggestion;
      if (page != null && s != null && s.brewId == source.brew.id) {
        final basis = source.method.ratioBasis;
        values = applySuggestion(values, s, basis);
        change = lowerFirst(
          suggestionHeadline(
            l10n,
            s,
            grinderName: page.context?.grinder?.name,
            basis: basis,
          ),
        );
      }
      return BrewForm(
        initialMethodId: start.methodId,
        initialParts: start.parts,
        initialWaterId: start.waterId,
        again: (
          values: values,
          change: change,
          recipeId: start.recipeId,
          sourceTitle: brewTitle(l10n, source),
          bagSwitched: start.bagSwitched,
        ),
      );
    }
    return BrewForm(
      entry: entry,
      initialMethodId: entry?.brew.methodId ?? defaults.methodId,
      initialParts: entry == null
          ? [if (defaults.lotId case final id?) (lotId: id, grams: 0)]
          : [for (final p in entry.parts) (lotId: p.lot.id, grams: p.grams)],
      initialWaterId: entry == null ? defaults.waterId : entry.brew.waterId,
    );
  }
}
