import '../db/app_database.dart';
import '../equipment/brew_values.dart';
import 'blend.dart';
import 'brew_timing.dart';

/// Form values of a brew (immutable); validated by the repository.
class BrewDraft {
  /// Creates a draft.
  const BrewDraft({
    required this.methodId,
    this.parts = const [],
    this.recipeId,
    required this.values,
    this.timing = const BrewTiming(),
    this.notes,
    this.waterId,
    this.tdsPercent,
  });

  /// The method used.
  final String methodId;

  /// The bags used with their grams, in order (R20, ADR-0059): none, one
  /// (its grams take the dose) or a blend of up to [maxBlendParts] whose
  /// grams add up to the dose.
  final List<BlendPartDraft> parts;

  /// The recipe followed, if any.
  final String? recipeId;

  /// The brew values; those the method does not show are dropped.
  final BrewValues values;

  /// The times; phases the method does not have are dropped.
  final BrewTiming timing;

  /// Free notes; blank is stored as null.
  final String? notes;

  /// The water used, if any (ADR-0039); not a method value, so a method
  /// change never drops it.
  final String? waterId;

  /// The cup's TDS in percent (ADR-0058); null = not measured. Not a method
  /// value, so a method change never drops it.
  final double? tdsPercent;
}

/// One bag of a brew with its coffee and grams.
class BrewPart {
  /// Creates a part.
  const BrewPart({
    required this.lot,
    required this.coffee,
    required this.grams,
  });

  /// The bag (archived included).
  final Lot lot;

  /// The coffee of the bag.
  final Coffee coffee;

  /// Grams taken from the bag.
  final double grams;
}

/// One brew with the rows it points at, for the diary and the detail.
class BrewEntry {
  /// Creates an entry.
  const BrewEntry({
    required this.brew,
    required this.method,
    this.parts = const [],
    this.grinder,
    this.recipe,
    this.rating,
    this.water,
  });

  /// The brew.
  final Brew brew;

  /// Its method (hidden ones included).
  final BrewMethod method;

  /// Its bags in position order; empty = no bag (R20).
  final List<BrewPart> parts;

  /// Whether it used more than one bag.
  bool get isBlend => parts.length > 1;

  /// The coffees used ("same coffee" compares these sets, BL22).
  Set<String> get coffeeIds => {for (final p in parts) p.coffee.id};

  /// Whether the brew used exactly the coffees [ids] (any bags).
  bool sameCoffeesAs(Set<String> ids) {
    final mine = coffeeIds;
    return mine.length == ids.length && mine.containsAll(ids);
  }

  /// Its grinder (archived included).
  final Grinder? grinder;

  /// The recipe it followed, if it still exists.
  final Recipe? recipe;

  /// Its rating, or null when it is not rated yet.
  final Rating? rating;

  /// Its water (archived included).
  final Water? water;
}
