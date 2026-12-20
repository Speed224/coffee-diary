import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/brew/dial_in.dart';
import '../../../core/catalog/catalog_kind.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/brew_method_config.dart';
import '../../../core/rating/rating_providers.dart';
import '../../stock/data/coffees_providers.dart';

/// A set of coffees (sorted ids joined with `,`; a blend has several) and
/// optionally the method to read.
typedef SuggestionKey = ({String coffees, String? methodId});

/// The key for [coffeeIds] (any order) and [methodId].
SuggestionKey suggestionKey(Set<String> coffeeIds, [String? methodId]) =>
    (coffees: (coffeeIds.toList()..sort()).join(','), methodId: methodId);

/// Everything the Suggestions page shows, derived on every build (DI27).
class SuggestionPage {
  /// Creates a page model.
  const SuggestionPage({
    this.methods = const [],
    this.method,
    this.trials = const [],
    this.context,
    this.target,
    this.suggestion,
  });

  /// Methods with trials of the set, latest use first.
  final List<BrewMethod> methods;

  /// The method read; null when the set has no brews.
  final BrewMethod? method;

  /// The brews of the set on [method], oldest first.
  final List<BrewEntry> trials;

  /// The engine context; null when the method has no style.
  final DialInContext? context;

  /// The time band to aim at.
  final TimeTarget? target;

  /// The suggestion for the next brew.
  final Suggestion? suggestion;
}

/// The built-in flavour keys of every rated brew.
final flavorKeysByBrewProvider = StreamProvider<Map<String, Set<String>>>(
  (ref) => ref.watch(ratingsRepositoryProvider).watchFlavorKeysByBrew(),
);

/// The page of one coffee set and method (DI25).
final suggestionPageProvider =
    Provider.family<AsyncValue<SuggestionPage>, SuggestionKey>((ref, key) {
      final diary = ref.watch(diaryProvider);
      final flavorsState = ref.watch(flavorKeysByBrewProvider);
      final viewsState = ref.watch(coffeeViewsProvider);
      if (!flavorsState.hasValue || !viewsState.hasValue) {
        return const AsyncLoading<SuggestionPage>();
      }
      final flavors = flavorsState.value!;
      final views = viewsState.value!;
      return diary.whenData((all) {
        final ids = key.coffees.split(',').toSet();
        // Newest first, as the diary is.
        final set = [
          for (final e in all)
            if (e.sameCoffeesAs(ids)) e,
        ];
        if (set.isEmpty) return const SuggestionPage();
        final methods = <BrewMethod>[];
        for (final e in set) {
          if (!methods.any((m) => m.id == e.method.id)) methods.add(e.method);
        }
        final method =
            methods.where((m) => m.id == key.methodId).firstOrNull ??
            methods.where((m) => m.style != null).firstOrNull ??
            methods.first;
        final trials = [
          for (final e in set.reversed)
            if (e.method.id == method.id) e,
        ];
        final style = method.style;
        if (style == null) {
          return SuggestionPage(
            methods: methods,
            method: method,
            trials: trials,
          );
        }
        final roasts = {
          for (final v in views)
            if (ids.contains(v.coffee.id))
              v.items[CatalogKind.roastLevel]?.firstOrNull?.builtInKey,
        };
        final context = DialInContext(
          style: style,
          tuning: tuningOf(method, style),
          ratioBasis: method.ratioBasis,
          roastKey: roasts.length == 1 ? roasts.single : null,
          grinder: scaleOf(trials.last.grinder),
        );
        final engine = [
          for (final e in trials)
            trialOf(e, flavorKeys: flavors[e.brew.id] ?? const {}),
        ];
        return SuggestionPage(
          methods: methods,
          method: method,
          trials: trials,
          context: context,
          target: timeTarget(engine, context),
          suggestion: suggestNext(engine, context),
        );
      });
    });
