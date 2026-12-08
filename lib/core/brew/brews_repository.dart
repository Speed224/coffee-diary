import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/repository_exceptions.dart';
import '../equipment/brew_values.dart';
import '../stock/depletion.dart';
import '../utils/ids.dart';
import '../utils/text.dart';
import 'blend.dart';
import 'brew_rules.dart';
import 'brew_timing.dart';
import 'extraction.dart';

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

  /// Its grinder (archived included).
  final Grinder? grinder;

  /// The recipe it followed, if it still exists.
  final Recipe? recipe;

  /// Its rating, or null when it is not rated yet.
  final Rating? rating;

  /// Its water (archived included).
  final Water? water;
}

/// Reads and writes brews; the only code that writes the `brews` table.
class BrewsRepository {
  /// Creates a repository; [now] is injectable for tests.
  BrewsRepository(this._db, this._depletion, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DepletionService _depletion;
  final DateTime Function() _now;

  /// The one joined query behind the diary and the detail.
  JoinedSelectStatement<HasResultSet, dynamic> _joined() {
    final lots = _db.lots;
    return _db.select(_db.brews).join([
      innerJoin(
        _db.brewMethods,
        _db.brewMethods.id.equalsExp(_db.brews.methodId),
      ),
      leftOuterJoin(_db.brewLots, _db.brewLots.brewId.equalsExp(_db.brews.id)),
      leftOuterJoin(lots, lots.id.equalsExp(_db.brewLots.lotId)),
      leftOuterJoin(_db.coffees, _db.coffees.id.equalsExp(lots.coffeeId)),
      leftOuterJoin(
        _db.grinders,
        _db.grinders.id.equalsExp(_db.brews.grinderId),
      ),
      leftOuterJoin(_db.recipes, _db.recipes.id.equalsExp(_db.brews.recipeId)),
      leftOuterJoin(_db.ratings, _db.ratings.brewId.equalsExp(_db.brews.id)),
      leftOuterJoin(_db.waters, _db.waters.id.equalsExp(_db.brews.waterId)),
    ]);
  }

  BrewPart? _part(TypedResult row) {
    final link = row.readTableOrNull(_db.brewLots);
    if (link == null) return null;
    return BrewPart(
      lot: row.readTable(_db.lots),
      coffee: row.readTable(_db.coffees),
      grams: link.grams,
    );
  }

  /// Folds the rows of [_joined] (brews x parts, a brew's rows next to each
  /// other) into one entry per brew.
  List<BrewEntry> _fold(List<TypedResult> rows) {
    final entries = <BrewEntry>[];
    String? lastId;
    var parts = <BrewPart>[];
    for (final row in rows) {
      final id = row.readTable(_db.brews).id;
      if (id != lastId) {
        parts = [];
        entries.add(
          BrewEntry(
            brew: row.readTable(_db.brews),
            method: row.readTable(_db.brewMethods),
            parts: parts,
            grinder: row.readTableOrNull(_db.grinders),
            recipe: row.readTableOrNull(_db.recipes),
            rating: row.readTableOrNull(_db.ratings),
            water: row.readTableOrNull(_db.waters),
          ),
        );
        lastId = id;
      }
      if (_part(row) case final part?) parts.add(part);
    }
    return entries;
  }

  /// Streams every brew, newest first (`brewedAt`, then `createdAt`).
  Stream<List<BrewEntry>> watchDiary() =>
      (_joined()..orderBy([
            OrderingTerm.desc(_db.brews.brewedAt),
            OrderingTerm.desc(_db.brews.createdAt),
            OrderingTerm.asc(_db.brews.id),
            OrderingTerm.asc(_db.brewLots.position),
          ]))
          .watch()
          .map(_fold);

  /// Streams the unrated brews saved at or after [since], oldest first
  /// (`createdAt`); the rating reminders are derived from it (ADR-0017).
  Stream<List<BrewEntry>> watchUnratedSince(DateTime since) =>
      (_joined()
            ..where(
              _db.ratings.brewId.isNull() &
                  _db.brews.createdAt.isBiggerOrEqualValue(since.toUtc()),
            )
            ..orderBy([
              OrderingTerm.asc(_db.brews.createdAt),
              OrderingTerm.asc(_db.brews.id),
              OrderingTerm.asc(_db.brewLots.position),
            ]))
          .watch()
          .map(_fold);

  /// Streams one brew, or null when it does not exist.
  Stream<BrewEntry?> watch(String id) =>
      (_joined()
            ..where(_db.brews.id.equals(id))
            ..orderBy([OrderingTerm.asc(_db.brewLots.position)]))
          .watch()
          .map((rows) => rows.isEmpty ? null : _fold(rows).single);

  /// Streams, per method id, when it was last used (latest `brewedAt`).
  Stream<Map<String, DateTime>> watchMethodLastUsed() {
    final last = _db.brews.brewedAt.max();
    final query = _db.selectOnly(_db.brews)
      ..addColumns([_db.brews.methodId, last])
      ..groupBy([_db.brews.methodId]);
    return query.watch().map(
      (rows) => {
        for (final r in rows)
          if (r.read(last) case final DateTime at)
            r.read(_db.brews.methodId)!: at,
      },
    );
  }

  Future<BrewMethod> _method(String id) async =>
      await (_db.select(
        _db.brewMethods,
      )..where((t) => t.id.equals(id))).getSingleOrNull() ??
      (throw const NotFoundException());

  Future<Brew> _brew(String id) async =>
      await (_db.select(
        _db.brews,
      )..where((t) => t.id.equals(id))).getSingleOrNull() ??
      (throw const NotFoundException());

  Future<bool> _exists(TableInfo<Table, dynamic> table, String id) async {
    final idColumn = table.columnsByName['id']! as GeneratedColumn<String>;
    final rows =
        await (_db.selectOnly(table)
              ..addColumns([idColumn])
              ..where(idColumn.equals(id))
              ..limit(1))
            .get();
    return rows.isNotEmpty;
  }

  /// Validates [d] against its method. [stored] and [storedTiming] are what
  /// an edited brew already has; it keeps them even if the method lacks them
  /// (B11).
  Future<
    ({
      BrewValues values,
      BrewTiming timing,
      String? recipeId,
      String? notes,
      double? tds,
      double dose,
    })
  >
  _checked(BrewDraft d, {BrewValues? stored, BrewTiming? storedTiming}) async {
    final method = await _method(d.methodId);
    final fields = {...method.fields, ...?stored?.present};
    final phases =
        TimerPhases.of(method) | (storedTiming?.present ?? const TimerPhases());
    final values = checkBrewValues(d.values.only(fields));
    final timing = checkBrewTiming(d.timing.only(phases));
    final tds = checkTds(d.tdsPercent);
    final grinder = values.grinderId;
    if (grinder != null && !await _exists(_db.grinders, grinder)) {
      throw const NotFoundException();
    }
    final dose = checkBlend(d.parts, values.doseGrams!);
    for (final part in d.parts) {
      if (!await _exists(_db.lots, part.lotId)) {
        throw const NotFoundException();
      }
    }
    final water = d.waterId;
    if (water != null && !await _exists(_db.waters, water)) {
      throw const NotFoundException();
    }
    String? recipeId;
    if (d.recipeId case final id?) {
      final recipe = await (_db.select(
        _db.recipes,
      )..where((t) => t.id.equals(id))).getSingleOrNull();
      if (recipe != null) {
        checkRecipeMethod(
          recipeId: id,
          recipeMethodId: recipe.methodId,
          brewMethodId: method.id,
        );
      }
      recipeId = recipe?.id;
    }
    return (
      values: values,
      timing: timing,
      recipeId: recipeId,
      notes: blankToNull(d.notes),
      tds: tds,
      dose: dose,
    );
  }

  Future<List<String>> _partLotIds(String brewId) async {
    final rows = await (_db.select(
      _db.brewLots,
    )..where((t) => t.brewId.equals(brewId))).get();
    return [for (final r in rows) r.lotId];
  }

  /// Replaces the parts of brew [brewId]: a single part takes [dose].
  Future<void> _writeParts(
    String brewId,
    List<BlendPartDraft> parts,
    double dose,
  ) async {
    await (_db.delete(
      _db.brewLots,
    )..where((t) => t.brewId.equals(brewId))).go();
    for (var i = 0; i < parts.length; i++) {
      await _db
          .into(_db.brewLots)
          .insert(
            BrewLotsCompanion.insert(
              brewId: brewId,
              lotId: parts[i].lotId,
              grams: parts.length == 1 ? dose : parts[i].grams!,
              position: i,
            ),
          );
    }
  }

  /// Adds a brew and returns its id and the bags it ran out.
  ///
  /// [brewedAt] defaults to now (the timer start when the timer was used).
  Future<({String id, DepletionResult depletion})> create(
    BrewDraft d, {
    DateTime? brewedAt,
  }) async {
    final id = newId();
    final depletion = await _depletion.track(
      {for (final p in d.parts) p.lotId},
      () async {
        final c = await _checked(d);
        final now = _now().toUtc();
        await _db
            .into(_db.brews)
            .insert(
              BrewsCompanion.insert(
                id: id,
                methodId: d.methodId,
                recipeId: Value(c.recipeId),
                doseGrams: c.dose,
                waterGrams: Value(c.values.waterGrams),
                beverageGrams: Value(c.values.beverageGrams),
                tdsPercent: Value(c.tds),
                waterTempC: Value(c.values.waterTempC),
                grinderId: Value(c.values.grinderId),
                grindSetting: Value(c.values.grindSetting),
                grindClicks: Value(c.values.grindClicks),
                grindRpm: Value(c.values.grindRpm),
                waterId: Value(d.waterId),
                totalTimeMs: Value(c.timing.totalMs),
                bloomPourEndMs: Value(c.timing.bloomPourEndMs),
                bloomEndMs: Value(c.timing.bloomEndMs),
                bloomPourGrams: Value(c.timing.bloomPourGrams),
                pours: Value(c.timing.pours),
                notes: Value(c.notes),
                brewedAt: (brewedAt ?? now).toUtc(),
                createdAt: now,
                updatedAt: now,
              ),
            );
        await _writeParts(id, d.parts, c.dose);
      },
    );
    return (id: id, depletion: depletion);
  }

  /// Replaces every value of brew [id]; keeps `brewedAt` and `createdAt`.
  ///
  /// Values and marks the brew already has survive a method change (B11).
  /// Throws [NotFoundException] when the brew does not exist.
  Future<DepletionResult> update(String id, BrewDraft d) async {
    await _brew(id);
    final oldParts = await _partLotIds(id);
    return _depletion.track(
      {...oldParts, for (final p in d.parts) p.lotId},
      () async {
        final current = await _brew(id);
        final c = await _checked(
          d,
          stored: current.values,
          storedTiming: current.timing,
        );
        await (_db.update(_db.brews)..where((t) => t.id.equals(id))).write(
          BrewsCompanion(
            methodId: Value(d.methodId),
            recipeId: Value(c.recipeId),
            doseGrams: Value(c.dose),
            waterGrams: Value(c.values.waterGrams),
            beverageGrams: Value(c.values.beverageGrams),
            tdsPercent: Value(c.tds),
            waterTempC: Value(c.values.waterTempC),
            grinderId: Value(c.values.grinderId),
            grindSetting: Value(c.values.grindSetting),
            grindClicks: Value(c.values.grindClicks),
            grindRpm: Value(c.values.grindRpm),
            waterId: Value(d.waterId),
            totalTimeMs: Value(c.timing.totalMs),
            bloomPourEndMs: Value(c.timing.bloomPourEndMs),
            bloomEndMs: Value(c.timing.bloomEndMs),
            bloomPourGrams: Value(c.timing.bloomPourGrams),
            pours: Value(c.timing.pours),
            notes: Value(c.notes),
            updatedAt: Value(_now().toUtc()),
          ),
        );
        await _writeParts(id, d.parts, c.dose);
      },
    );
  }

  /// Deletes brew [id]; the grams go back to its bag.
  ///
  /// Throws [NotFoundException] when it does not exist.
  Future<void> delete(String id) => _db.transaction(() async {
    await _brew(id);
    await (_db.delete(_db.brews)..where((t) => t.id.equals(id))).go();
  });
}
