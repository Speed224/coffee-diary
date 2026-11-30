import '../db/app_database.dart';
import 'lots_repository.dart';
import 'stock_math.dart';

/// Outcome of a tracked change: bags archived and bags to ask about.
class DepletionResult {
  /// Creates a result.
  const DepletionResult({this.archived = const [], this.proposed = const []});

  /// Ids of bags archived automatically.
  final List<String> archived;

  /// Ids of bags the user should be asked to archive.
  final List<String> proposed;

  /// True when nothing was archived or proposed.
  bool get isEmpty => archived.isEmpty && proposed.isEmpty;
}

/// Detects bags that ran out because of a change (ADR-0009).
///
/// Transition-based: a bag is reported once, when its remaining grams go from
/// above zero to zero or less.
class DepletionService {
  /// Creates the service; [autoArchive] reads the current setting.
  DepletionService(this._lots, this._db, {required this.autoArchive});

  final LotsRepository _lots;
  final AppDatabase _db;

  /// Reads the auto-archive setting at the moment a change is tracked.
  final bool Function() autoArchive;

  /// Runs [change] and reports the bags in [lotIds] it depleted.
  ///
  /// Reads, change and auto-archive share one transaction: if [change]
  /// throws, nothing is archived.
  Future<DepletionResult> track(
    Set<String> lotIds,
    Future<void> Function() change,
  ) {
    return _db.transaction(() async {
      final before = {for (final id in lotIds) id: await _remaining(id)};
      await change();
      final archived = <String>[];
      final proposed = <String>[];
      final auto = autoArchive();
      for (final id in lotIds) {
        final prior = before[id];
        final after = await _remaining(id);
        if (prior == null || after == null) continue;
        if (!crossedDepletion(prior, after) || await _isArchived(id)) continue;
        if (auto) {
          await _lots.setArchived(id, true);
          archived.add(id);
        } else {
          proposed.add(id);
        }
      }
      return DepletionResult(archived: archived, proposed: proposed);
    });
  }

  Future<double?> _remaining(String id) async =>
      await _lot(id) == null ? null : _lots.remainingGrams(id);

  Future<bool> _isArchived(String id) async =>
      (await _lot(id))?.archived ?? false;

  Future<Lot?> _lot(String id) =>
      (_db.select(_db.lots)..where((t) => t.id.equals(id))).getSingleOrNull();
}
