import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/repository_exceptions.dart';
import '../equipment/brew_values.dart';
import '../stock/depletion.dart';
import '../utils/ids.dart';
import '../utils/text.dart';
import 'brew_rules.dart';
import 'brew_timing.dart';
import 'extraction.dart';

/// Form values of a brew (immutable); validated by the repository.
class BrewDraft {
  /// Creates a draft.
  const BrewDraft({
    required this.methodId,
    this.lotId,
    this.recipeId,
    required this.values,
    this.timing = const BrewTiming(),
    this.notes,
    this.waterId,
    this.tdsPercent,
  });

  /// The method used.
  final String methodId;

  /// The bag used, if any.
  final String? lotId;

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

/// One brew with the rows it points at, for the diary and the detail.
class BrewEntry {
  /// Creates an entry.
  const BrewEntry({
    required this.brew,
    required this.method,
    this.lot,
    this.coffee,
    this.grinder,
    this.recipe,
    this.rating,
    this.water,
  });

  /// The brew.
  final Brew brew;

  /// Its method (hidden ones included).
  final BrewMethod method;

  /// Its bag, if any (archived included).
  final Lot? lot;

  /// The coffee of the bag.
  final Coffee? coffee;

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
      leftOuterJoin(lots, lots.id.equalsExp(_db.brews.lotId)),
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

  BrewEntry _entry(TypedResult row) => BrewEntry(
    brew: row.readTable(_db.brews),
    method: row.readTable(_db.brewMethods),
    lot: row.readTableOrNull(_db.lots),
    coffee: row.readTableOrNull(_db.coffees),
    grinder: row.readTableOrNull(_db.grinders),
    recipe: row.readTableOrNull(_db.recipes),
    rating: row.readTableOrNull(_db.ratings),
    water: row.readTableOrNull(_db.waters),
  );

  /// Streams every brew, newest first (`brewedAt`, then `createdAt`).
  Stream<List<BrewEntry>> watchDiary() =>
      (_joined()..orderBy([
            OrderingTerm.desc(_db.brews.brewedAt),
            OrderingTerm.desc(_db.brews.createdAt),
          ]))
          .watch()
          .map((rows) => [for (final r in rows) _entry(r)]);

  /// Streams the unrated brews saved at or after [since], oldest first
  /// (`createdAt`); the rating reminders are derived from it (ADR-0017).
  Stream<List<BrewEntry>> watchUnratedSince(DateTime since) =>
      (_joined()
            ..where(
              _db.ratings.brewId.isNull() &
                  _db.brews.createdAt.isBiggerOrEqualValue(since.toUtc()),
            )
            ..orderBy([OrderingTerm.asc(_db.brews.createdAt)]))
          .watch()
          .map((rows) => [for (final r in rows) _entry(r)]);

  /// Streams one brew, or null when it does not exist.
  Stream<BrewEntry?> watch(String id) =>
      (_joined()..where(_db.brews.id.equals(id))).watch().map(
        (rows) => rows.isEmpty ? null : _entry(rows.first),
      );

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
    final lot = d.lotId;
    if (lot != null && !await _exists(_db.lots, lot)) {
      throw const NotFoundException();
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
    );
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
      {
        ...{d.lotId}.nonNulls,
      },
      () async {
        final c = await _checked(d);
        final now = _now().toUtc();
        await _db
            .into(_db.brews)
            .insert(
              BrewsCompanion.insert(
                id: id,
                lotId: Value(d.lotId),
                methodId: d.methodId,
                recipeId: Value(c.recipeId),
                doseGrams: c.values.doseGrams!,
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
      },
    );
    return (id: id, depletion: depletion);
  }

  /// Replaces every value of brew [id]; keeps `brewedAt` and `createdAt`.
  ///
  /// Values and marks the brew already has survive a method change (B11).
  /// Throws [NotFoundException] when the brew does not exist.
  Future<DepletionResult> update(String id, BrewDraft d) async {
    final old = await _brew(id);
    return _depletion.track(
      {
        ...{old.lotId, d.lotId}.nonNulls,
      },
      () async {
        final current = await _brew(id);
        final c = await _checked(
          d,
          stored: current.values,
          storedTiming: current.timing,
        );
        await (_db.update(_db.brews)..where((t) => t.id.equals(id))).write(
          BrewsCompanion(
            lotId: Value(d.lotId),
            methodId: Value(d.methodId),
            recipeId: Value(c.recipeId),
            doseGrams: Value(c.values.doseGrams!),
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
