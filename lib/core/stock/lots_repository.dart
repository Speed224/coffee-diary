import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/repository_exceptions.dart';
import '../utils/ids.dart';
import '../utils/text.dart';
import 'stock_math.dart';

/// Thrown when deleting a coffee or lot that brews still reference.
class StockInUseException extends InUseException {
  /// Creates the exception.
  const StockInUseException();
}

/// Form values of a lot (immutable); validated by the repository.
class LotDraft {
  /// Creates a draft.
  const LotDraft({
    required this.weightGrams,
    this.roastDate,
    this.purchaseDate,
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
    final used = _db.brews.doseGrams.sum();
    final last = _db.brews.brewedAt.max();
    final query = _db.select(_db.lots).join([
      leftOuterJoin(_db.brews, _db.brews.lotId.equalsExp(_db.lots.id)),
      if (withCoffee)
        innerJoin(_db.coffees, _db.coffees.id.equalsExp(_db.lots.coffeeId)),
    ])..addColumns([used, last]);
    query.groupBy([_db.lots.id]);
    return (
      query: query,
      read: (row) => LotStock(
        lot: row.readTable(_db.lots),
        usedGrams: row.read(used) ?? 0,
        lastBrewedAt: row.read(last),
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

  /// Grams left in [lotId] (weight minus brews), rounded to 0.1 g.
  Future<double> remainingGrams(String lotId) async {
    final used = _db.brews.doseGrams.sum();
    final usedRow =
        await (_db.selectOnly(_db.brews)
              ..addColumns([used])
              ..where(_db.brews.lotId.equals(lotId)))
            .getSingle();
    final lot = await (_db.select(
      _db.lots,
    )..where((t) => t.id.equals(lotId))).getSingle();
    return LotStock(
      lot: lot,
      usedGrams: usedRow.read(used) ?? 0,
    ).remainingGrams;
  }

  /// Inserts a bag for [coffeeId]; returns its new id.
  Future<String> insert(String coffeeId, LotDraft draft) async {
    final id = newId();
    final now = _utcNow;
    await _db
        .into(_db.lots)
        .insert(
          LotsCompanion.insert(
            id: id,
            coffeeId: coffeeId,
            weightGrams: _checkedWeight(draft.weightGrams),
            createdAt: now,
            updatedAt: now,
            roastDate: Value(draft.roastDate),
            purchaseDate: Value(draft.purchaseDate),
            price: Value(_checkedPrice(draft.price)),
            lowStockThresholdGrams: Value(
              _checkedThreshold(draft.lowStockThresholdGrams),
            ),
            notes: Value(blankToNull(draft.notes)),
          ),
        );
    return id;
  }

  /// Replaces the editable fields of bag [id] and bumps `updatedAt`.
  Future<void> update(String id, LotDraft draft) async {
    await (_db.update(_db.lots)..where((t) => t.id.equals(id))).write(
      LotsCompanion(
        weightGrams: Value(_checkedWeight(draft.weightGrams)),
        roastDate: Value(draft.roastDate),
        purchaseDate: Value(draft.purchaseDate),
        price: Value(_checkedPrice(draft.price)),
        lowStockThresholdGrams: Value(
          _checkedThreshold(draft.lowStockThresholdGrams),
        ),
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
        await (_db.selectOnly(_db.brews)
              ..addColumns([_db.brews.id])
              ..where(_db.brews.lotId.equals(id))
              ..limit(1))
            .get();
    if (used.isNotEmpty) throw const StockInUseException();
    await (_db.delete(_db.lots)..where((t) => t.id.equals(id))).go();
  }

  int _checkedWeight(int grams) {
    RangeError.checkValueInInterval(grams, 1, 100000, 'weightGrams');
    return grams;
  }

  int? _checkedThreshold(int? grams) {
    if (grams != null) {
      RangeError.checkValueInInterval(grams, 0, 5000, 'lowStockThresholdGrams');
    }
    return grams;
  }

  double? _checkedPrice(double? price) {
    if (price != null) {
      if (!price.isFinite) {
        throw ArgumentError.value(price, 'price', 'must be finite');
      }
      if (price < 0 || price > 1000000) {
        throw RangeError.value(price, 'price', 'must be 0..1000000');
      }
    }
    return price;
  }
}
