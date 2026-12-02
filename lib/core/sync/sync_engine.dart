import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../db/app_database.dart';
import '../utils/fold.dart';
import 'https_fetcher.dart';
import 'sync_apply.dart';
import 'sync_fetch.dart';
import 'sync_ids.dart';
import 'sync_plan.dart';
import 'sync_report.dart';

export 'sync_report.dart';

/// Downloads datasets from every enabled source and applies them with the
/// rules of [planTarget] in one transaction (ADR-0043). Never runs on its own.
class SyncEngine {
  /// Creates an engine. [builtInLabels]: per target key, the name keys of
  /// the built-in values in every app locale (a catalog value with such a
  /// label is skipped).
  SyncEngine(
    this._db,
    this._fetcher, {
    this.builtInLabels = const {},
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final HttpsFetcher _fetcher;
  final DateTime Function() _now;

  /// Name keys that are always taken, per target key.
  final Map<String, Set<String>> builtInLabels;

  bool _cancelled = false;

  /// Stops the network phase; the run then writes nothing.
  void cancel() {
    _cancelled = true;
    _fetcher.close();
  }

  /// Syncs [targetKeys] from every enabled source.
  Future<SyncReport> run(
    Set<String> targetKeys, {
    void Function(SyncProgress)? onProgress,
  }) async {
    final now = _now().toUtc();
    final sources = await (_db.select(
      _db.syncSources,
    )..where((s) => s.enabled.equals(true) & s.removed.equals(false))).get();
    sources.sort((a, b) {
      if (a.id == defaultSourceId) return -1;
      if (b.id == defaultSourceId) return 1;
      return compareFolded(a.name, b.name);
    });
    final fetched = <FetchedSource>[];
    for (final source in sources) {
      if (_cancelled) break;
      fetched.add(
        await fetchSource(
          _db,
          _fetcher,
          source,
          targetKeys,
          now,
          cancelled: () => _cancelled,
          onProgress: onProgress,
        ),
      );
    }
    if (_cancelled) return const SyncReport([], cancelled: true);
    onProgress?.call(
      SyncProgress(sources.firstOrNull?.name ?? '', applying: true),
    );
    try {
      final counts = await _db.transaction(
        () => SyncApplier(
          _db,
          builtInLabels: builtInLabels,
        ).apply(fetched, targetKeys, now),
      );
      return SyncReport([
        for (final (i, f) in fetched.indexed)
          SourceReport(
            sourceName: f.source.name,
            failure: f.failure,
            httpStatus: f.httpStatus,
            counts: counts[i],
            problems: f.problems,
          ),
      ]);
    } on Exception catch (e) {
      debugPrint('Sync failed: $e');
      return SyncReport([
        for (final f in fetched)
          SourceReport(
            sourceName: f.source.name,
            failure: SourceFailure.invalid,
          ),
      ]);
    }
  }
}
