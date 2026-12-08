import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/repository_exceptions.dart';
import '../utils/ids.dart';
import '../utils/text.dart';
import 'lot_rules.dart';
import 'stock_math.dart';

/// Thrown when deleting a coffee or lot that brews still reference.
class StockInUseException extends InUseException {
  /// Creates the exception.
  const StockInUseException();
}

/// Thrown when deleting a coffee whose bags [brewCount] brews still use.
class CoffeeInUseException extends StockInUseException {
  /// Creates the exception.
  const CoffeeInUseException(this.brewCount);

  /// How many brews use the coffee's bags.
  final int brewCount;
}

/// Form values of a lot (immutable); validated by the repository.
class LotDraft {
  /// Creates a draft.
  const LotDraft({
    required this.weightGrams,
    this.roastDate,
    this.purchaseDate,
    this.openedDate,
    this.price,
    this.lowStockThresholdGrams,
    this.notes,
  });

  /// Bag weight in grams (1-100000).
  final int weightGrams;

  /// Date-only roast date (`DateTime.utc(y, m, d)`).
  final DateTime? roastDate;

  /// Date-only purchase date (`DateTime.utc(y, m, d)`).
  final DateTime? purchaseDate;

  /// Date-only opened date (`DateTime.utc(y, m, d)`); null = first brew's day.
  final DateTime? openedDate;

  /// Plain-number price (finite, 0..1,000,000).
  final double? price;

  /// Threshold in grams (0-5000); `null` uses the settings default.
  final int? lowStockThresholdGrams;

  /// Free notes; blank is stored as `null`.
  final String? notes;
}

/// Reads and writes bags and derives the grams left from brews.
///
/// This is the only place that computes remaining grams (ADR-0009).
class LotsRepository {
  /// Creates a repository; [now] is injectable for tests.
  LotsRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  DateTime get _utcNow => _now().toUtc();

  /// The one query behind [watchAll] and [watchChoices]: each bag with its
  /// used grams and last brew time, and its coffee when [withCoffee].
  ({
    JoinedSelectStatement<HasResultSet, dynamic> query,
    LotStock Function(TypedResult row) read,
  })
  _stockQuery({bool withCoffee = false}) {
    final used = _db.brewLots.grams.sum();
    final last = _db.brews.brewedAt.max();
    final first = _db.brews.brewedAt.min();
    // A correlated subquery, never a second join: two joined child tables
    // would multiply the sums (ADR-0054).
    final withdrawn = subqueryExpression<double>(
      _db.selectOnly(_db.lotWithdrawals)
        ..addColumns([_db.lotWithdrawals.grams.sum()])
        ..where(_db.lotWithdrawals.lotId.equalsExp(_db.lots.id)),
    );
    final query = _db.select(_db.lots).join([
      // A chain (lots - parts - brews), not two child tables of lots: no
      // multiplied sums (ADR-0059).
      leftOuterJoin(_db.brewLots, _db.brewLots.lotId.equalsExp(_db.lots.id)),
      leftOuterJoin(_db.brews, _db.brews.id.equalsExp(_db.brewLots.brewId)),
      if (withCoffee)
        innerJoin(_db.coffees, _db.coffees.id.equalsExp(_db.lots.coffeeId)),
    ])..addColumns([used, last, first, withdrawn]);
    query.groupBy([_db.lots.id]);
    return (
      query: query,
      read: (row) => LotStock(
        lot: row.readTable(_db.lots),
        usedGrams: row.read(used) ?? 0,
        withdrawnGrams: row.read(withdrawn) ?? 0,
        lastBrewedAt: row.read(last),
        firstBrewedAt: row.read(first),
      ),
    );
  }

  /// Streams every bag with its used grams, from one joined query.
  Stream<List<LotStock>> watchAll() {
    final q = _stockQuery();
    return q.query.watch().map((rows) => [for (final r in rows) q.read(r)]);
  }

  /// Streams every bag with its coffee, for the bag picker (unsorted).
  Stream<List<LotChoice>> watchChoices() {
    final q = _stockQuery(withCoffee: true);
    return q.query.watch().map(
      (rows) => [
        for (final r in rows)
          LotChoice(stock: q.read(r), coffee: r.readTable(_db.coffees)),
      ],
    );
  }

  /// Grams left in [lotId] (weight minus brews and removals), rounded to
  /// 0.1 g.
  Future<double> remainingGrams(String lotId) async {
    final used = _db.brewLots.grams.sum();
    final usedRow =
        await (_db.selectOnly(_db.brewLots)
              ..addColumns([used])
              ..where(_db.brewLots.lotId.equals(lotId)))
            .getSingle();
    final withdrawn = _db.lotWithdrawals.grams.sum();
    final withdrawnRow =
        await (_db.selectOnly(_db.lotWithdrawals)
              ..addColumns([withdrawn])
              ..where(_db.lotWithdrawals.lotId.equals(lotId)))
            .getSingle();
    final lot = await (_db.select(
      _db.lots,
    )..where((t) => t.id.equals(lotId))).getSingle();
    return LotStock(
      lot: lot,
      usedGrams: usedRow.read(used) ?? 0,
      withdrawnGrams: withdrawnRow.read(withdrawn) ?? 0,
    ).remainingGrams;
  }

  LotNumbers _numbers(LotDraft d) => checkLotNumbers(
    weightGrams: d.weightGrams,
    lowStockThresholdGrams: d.lowStockThresholdGrams,
    price: d.price,
  );

  /// Inserts a bag for [coffeeId]; returns its new id.
  Future<String> insert(String coffeeId, LotDraft draft) async {
    final numbers = _numbers(draft);
    final id = newId();
    final now = _utcNow;
    await _db
        .into(_db.lots)
        .insert(
          LotsCompanion.insert(
            id: id,
            coffeeId: coffeeId,
            weightGrams: numbers.weightGrams,
            createdAt: now,
            updatedAt: now,
            roastDate: Value(draft.roastDate),
            purchaseDate: Value(draft.purchaseDate),
            openedDate: Value(draft.openedDate),
            price: Value(numbers.price),
            lowStockThresholdGrams: Value(numbers.lowStockThresholdGrams),
            notes: Value(blankToNull(draft.notes)),
          ),
        );
    return id;
  }

  /// Replaces the editable fields of bag [id] and bumps `updatedAt`.
  Future<void> update(String id, LotDraft draft) async {
    final numbers = _numbers(draft);
    await (_db.update(_db.lots)..where((t) => t.id.equals(id))).write(
      LotsCompanion(
        weightGrams: Value(numbers.weightGrams),
        roastDate: Value(draft.roastDate),
        purchaseDate: Value(draft.purchaseDate),
        openedDate: Value(draft.openedDate),
        price: Value(numbers.price),
        lowStockThresholdGrams: Value(numbers.lowStockThresholdGrams),
        notes: Value(blankToNull(draft.notes)),
        updatedAt: Value(_utcNow),
      ),
    );
  }

  /// Archives or unarchives bag [id] and bumps `updatedAt`.
  Future<void> setArchived(String id, bool archived) async {
    await (_db.update(_db.lots)..where((t) => t.id.equals(id))).write(
      LotsCompanion(archived: Value(archived), updatedAt: Value(_utcNow)),
    );
  }

  /// Deletes bag [id]; throws [StockInUseException] if brews reference it.
  Future<void> delete(String id) async {
    final used =
        await (_db.selectOnly(_db.brewLots)
              ..addColumns([_db.brewLots.brewId])
              ..where(_db.brewLots.lotId.equals(id))
              ..limit(1))
            .get();
    if (used.isNotEmpty) throw const StockInUseException();
    await (_db.delete(_db.lots)..where((t) => t.id.equals(id))).go();
  }

  /// Records [grams] removed from bag [lotId] now; returns the stored row.
  ///
  /// Throws [NotFoundException] for a missing bag, [ArgumentError] or
  /// [RangeError] through [checkWithdrawal].
  Future<LotWithdrawal> removeGrams(
    String lotId,
    double grams, {
    String? reason,
  }) async {
    final checked = checkWithdrawal(grams: grams, reason: reason);
    final bag = await (_db.select(
      _db.lots,
    )..where((t) => t.id.equals(lotId))).getSingleOrNull();
    if (bag == null) throw const NotFoundException();
    final now = _utcNow;
    final row = LotWithdrawal(
      id: newId(),
      createdAt: now,
      updatedAt: now,
      lotId: lotId,
      grams: checked.grams,
      removedAt: now,
      reason: checked.reason,
    );
    await _db.into(_db.lotWithdrawals).insert(row);
    return row;
  }

  /// Deletes removal [id]; returns the deleted row (for Undo), null if
  /// missing.
  Future<LotWithdrawal?> deleteWithdrawal(String id) =>
      _db.transaction(() async {
        final query = _db.select(_db.lotWithdrawals)
          ..where((t) => t.id.equals(id));
        final row = await query.getSingleOrNull();
        if (row != null) await _db.delete(_db.lotWithdrawals).delete(row);
        return row;
      });

  /// Puts a deleted removal back exactly (same id, grams, reason, times).
  /// A plain insert: it throws when the bag is gone.
  Future<void> restoreWithdrawal(LotWithdrawal row) =>
      _db.into(_db.lotWithdrawals).insert(row);

  /// The removals of bag [lotId], newest first.
  Stream<List<LotWithdrawal>> watchWithdrawals(String lotId) =>
      (_db.select(_db.lotWithdrawals)
            ..where((t) => t.lotId.equals(lotId))
            ..orderBy([
              (t) => OrderingTerm.desc(t.removedAt),
              (t) => OrderingTerm.desc(t.createdAt),
            ]))
          .watch();
}
