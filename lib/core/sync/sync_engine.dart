import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../db/app_database.dart';
import '../equipment/brew_field.dart';
import '../export/export_tables.dart';
import '../utils/fold.dart';
import 'https_fetcher.dart';
import 'sync_content.dart';
import 'sync_format.dart';
import 'sync_ids.dart';
import 'sync_plan.dart';
import 'sync_targets.dart';

/// Why a whole source was skipped.
enum SourceFailure {
  /// No connection.
  offline,

  /// The server answered with an error, timed out or failed TLS.
  unreachable,

  /// No manifest at the address (HTTP 404).
  notFound,

  /// The manifest (or the run) is not valid.
  invalid,

  /// The manifest is newer than this app reads.
  newerFormat,

  /// Not https, or redirected to http.
  insecure,
}

/// A dataset that was skipped.
class DatasetProblem {
  /// Creates the problem.
  const DatasetProblem(
    this.datasetId, {
    this.detail = '',
    this.needsNewerApp = false,
  });

  /// The manifest id of the dataset.
  final String datasetId;

  /// Where and why (record id and field), for an invalid dataset.
  final String detail;

  /// The dataset's schema is newer than this app reads.
  final bool needsNewerApp;
}

/// What a run did with one source.
class SourceReport {
  /// Creates the report.
  const SourceReport({
    required this.sourceName,
    this.failure,
    this.httpStatus,
    this.counts = const {},
    this.problems = const [],
  });

  /// The source's name.
  final String sourceName;

  /// Set when the whole source was skipped.
  final SourceFailure? failure;

  /// The HTTP status of an [SourceFailure.unreachable] answer, if any.
  final int? httpStatus;

  /// The outcomes, summed over the targets.
  final Map<SyncOutcome, int> counts;

  /// The datasets that were skipped.
  final List<DatasetProblem> problems;
}

/// The result of a run.
class SyncReport {
  /// Creates the report.
  const SyncReport(this.sources, {this.cancelled = false});

  /// One report per enabled source, in run order.
  final List<SourceReport> sources;

  /// The user cancelled: nothing was written.
  final bool cancelled;

  /// Whether the run changed or reported anything about the user's data.
  bool get changed => sources.any(
    (s) => s.counts.entries.any((e) => e.value > 0 && _changes.contains(e.key)),
  );

  static const _changes = {
    SyncOutcome.added,
    SyncOutcome.updated,
    SyncOutcome.keptEdited,
    SyncOutcome.keptUsed,
    SyncOutcome.goneUpstream,
  };

  /// Whether every source failed for want of a connection.
  bool get allOffline =>
      sources.isNotEmpty &&
      sources.every((s) => s.failure == SourceFailure.offline);

  /// Whether the result sheet is worth showing: a change, a failure or a
  /// problem. Skips alone are "Up to date" (they repeat every run).
  bool get worthShowing =>
      changed || sources.any((s) => s.failure != null || s.problems.isNotEmpty);
}

/// What a run is doing now (progress dialog).
class SyncProgress {
  /// Creates the progress.
  const SyncProgress(this.sourceName, {this.datasetId, this.applying = false});

  /// The source being read.
  final String sourceName;

  /// The dataset being downloaded; null while reading the manifest.
  final String? datasetId;

  /// Writing to the database.
  final bool applying;
}

/// What the network phase read from one source.
class _Fetched {
  _Fetched(this.source);

  final SyncSource source;
  SourceFailure? failure;
  int? httpStatus;
  bool manifestRead = false;
  final Map<String, List<UpstreamRecord<DataClass>>> upstream = {};
  final Set<String> incomplete = {};
  final List<DatasetProblem> problems = [];
}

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
    final fetched = <_Fetched>[];
    for (final source in sources) {
      if (_cancelled) break;
      fetched.add(await _fetch(source, targetKeys, now, onProgress));
    }
    if (_cancelled) return const SyncReport([], cancelled: true);
    onProgress?.call(
      SyncProgress(sources.firstOrNull?.name ?? '', applying: true),
    );
    try {
      final counts = await _db.transaction(
        () => _apply(fetched, targetKeys, now),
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

  /// The network phase for one source: no DB writes.
  Future<_Fetched> _fetch(
    SyncSource source,
    Set<String> targetKeys,
    DateTime now,
    void Function(SyncProgress)? onProgress,
  ) async {
    final out = _Fetched(source);
    onProgress?.call(SyncProgress(source.name));
    final SyncManifest manifest;
    try {
      manifest = parseManifest(
        await _fetcher.get(
          Uri.parse('${source.baseUrl}manifest.json'),
          maxBytes: maxManifestBytes,
        ),
      );
    } on FetchException catch (e) {
      out
        ..failure = _failureOf(e)
        ..httpStatus = e.status;
      return out;
    } on NewerFormatException {
      return out..failure = SourceFailure.newerFormat;
    } on SyncFormatException catch (e) {
      debugPrint('Sync manifest invalid: $e');
      return out..failure = SourceFailure.invalid;
    } on FormatException {
      return out..failure = SourceFailure.insecure;
    }
    out.manifestRead = true;
    final order = [for (final t in syncTargets) t.key];
    final entries = [
      for (final d in manifest.datasets)
        if (targetKeys.contains(d.target) && order.contains(d.target)) d,
    ]..sort((a, b) => order.indexOf(a.target) - order.indexOf(b.target));
    final methods = <String, Set<BrewField>>{};
    for (final entry in entries) {
      if (_cancelled) break;
      final target = syncTargetOf(entry.target);
      if (entry.schemaVersion > target.schemaVersion) {
        out.problems.add(DatasetProblem(entry.id, needsNewerApp: true));
        out.incomplete.add(target.key);
        continue;
      }
      onProgress?.call(SyncProgress(source.name, datasetId: entry.id));
      try {
        final bytes = await _fetcher.get(
          datasetUri(source.baseUrl, entry.path, entry.version),
          maxBytes: maxDatasetBytes,
        );
        final records = upstreamRecords(
          _db,
          parseDataset(bytes, entry, target),
          target,
          sourceId: source.id,
          now: now,
          methods: methods,
        );
        final list = out.upstream.putIfAbsent(target.key, () => []);
        final seen = {for (final r in list) r.recordId};
        final repeated = records.where((r) => seen.contains(r.recordId));
        if (repeated.isNotEmpty) {
          throw SyncFormatException(
            '${entry.id}#${repeated.first.recordId}',
            'id repeats another dataset',
          );
        }
        list.addAll(records);
      } on FetchException catch (e) {
        if (e.failure == FetchFailure.offline ||
            e.failure == FetchFailure.timeout) {
          // The connection dropped: nothing of this source is trusted.
          out
            ..failure = _failureOf(e)
            ..upstream.clear()
            ..problems.clear();
          return out;
        }
        out.problems.add(
          DatasetProblem(
            entry.id,
            detail: e.status == null ? e.failure.name : 'HTTP ${e.status}',
          ),
        );
        out.incomplete.add(target.key);
      } on SyncFormatException catch (e) {
        out.problems.add(DatasetProblem(entry.id, detail: e.where));
        out.incomplete.add(target.key);
        debugPrint('Sync dataset invalid: $e');
      } on FormatException catch (e) {
        out.problems.add(DatasetProblem(entry.id, detail: e.message));
        out.incomplete.add(target.key);
      }
    }
    return out;
  }

  static SourceFailure _failureOf(FetchException e) => switch (e.failure) {
    FetchFailure.offline => SourceFailure.offline,
    FetchFailure.notFound => SourceFailure.notFound,
    FetchFailure.insecure => SourceFailure.insecure,
    FetchFailure.tooLarge => SourceFailure.invalid,
    FetchFailure.timeout ||
    FetchFailure.httpStatus ||
    FetchFailure.tls => SourceFailure.unreachable,
  };

  /// The write phase, inside the transaction: per target (apply order), per
  /// source. Returns the counts per fetched source.
  Future<List<Map<SyncOutcome, int>>> _apply(
    List<_Fetched> fetched,
    Set<String> targetKeys,
    DateTime now,
  ) async {
    final counts = [for (final _ in fetched) <SyncOutcome, int>{}];
    for (final target in syncTargets) {
      if (!targetKeys.contains(target.key)) continue;
      for (final (i, f) in fetched.indexed) {
        if (!f.manifestRead || f.failure != null) continue;
        final plan = await _planOne(f, target);
        await _write(f.source.id, target, plan, now);
        for (final MapEntry(:key, :value) in plan.counts.entries) {
          counts[i][key] = (counts[i][key] ?? 0) + value;
        }
      }
    }
    for (final f in fetched) {
      if (!f.manifestRead || f.failure != null) continue;
      await (_db.update(_db.syncSources)
            ..where((s) => s.id.equals(f.source.id)))
          .write(SyncSourcesCompanion(lastSyncedAt: Value(now)));
    }
    return counts;
  }

  Future<SyncTargetPlan<DataClass>> _planOne(
    _Fetched f,
    SyncTarget target,
  ) async {
    final sourceId = f.source.id;
    final table = exportTableOf(target.tableKey);
    final records =
        await (_db.select(_db.syncRecords)..where(
              (r) => r.sourceId.equals(sourceId) & r.target.equals(target.key),
            ))
            .get();
    final rows = <String, LocalRow>{};
    for (final row in await _targetRows(target)) {
      final json = table.rowJson(row);
      rows['${json['id']}'] = LocalRow(
        content: syncContent(table, row),
        nameKey: syncRowNameKey(target, json),
      );
    }
    final upstream = <UpstreamRecord<DataClass>>[];
    for (final r
        in f.upstream[target.key] ?? const <UpstreamRecord<DataClass>>[]) {
      upstream.add(
        UpstreamRecord(
          recordId: r.recordId,
          row: r.row,
          content: r.content,
          nameKey: r.nameKey,
          refsMissing: await _refsMissing(target, table.rowJson(r.row)),
        ),
      );
    }
    return planTarget(
      sourceId: sourceId,
      targetKey: target.key,
      upstream: upstream,
      records: {
        for (final r in records)
          r.recordId: KnownRecord(
            state: r.state,
            baseline: r.baseline,
            goneUpstream: r.goneUpstream,
          ),
      },
      rows: rows,
      used: await _used(target, sourceId),
      takenNameKeys: {
        for (final r in rows.values) r.nameKey,
        ...?builtInLabels[target.key],
      },
      complete: !f.incomplete.contains(target.key),
      same: SyncContentEquality(_db, table).call,
    );
  }

  /// The rows of [target]'s table that belong to it (catalog: its kind).
  Future<List<DataClass>> _targetRows(SyncTarget target) async {
    final table = exportTableOf(target.tableKey);
    final fixed = {
      for (final e in target.fixed.entries)
        if (e.value != null) e.key: e.value,
    };
    final rows = await _db.select(table.table(_db)).get();
    if (fixed.isEmpty) return rows;
    return [
      for (final row in rows)
        if (fixed.entries.every((e) => table.rowJson(row)[e.key] == e.value))
          row,
    ];
  }

  /// Whether a row that a reference of [json] points at is missing.
  Future<bool> _refsMissing(
    SyncTarget target,
    Map<String, Object?> json,
  ) async {
    for (final MapEntry(key: field, value: refTarget) in target.refs.entries) {
      final id = json[field];
      if (id is! String) continue;
      final t = exportTableOf(syncTargetOf(refTarget).tableKey).table(_db);
      final found = await _db
          .customSelect(
            'SELECT 1 FROM ${t.actualTableName} WHERE id = ? LIMIT 1',
            variables: [Variable.withString(id)],
          )
          .get();
      if (found.isEmpty) return true;
    }
    return false;
  }

  /// The ids of [target]'s rows that count as used ([SyncUse]).
  Future<Set<String>> _used(SyncTarget target, String sourceId) async {
    final used = <String>{};
    for (final use in target.uses) {
      final t = exportTableOf(use.tableKey).table(_db);
      final column = t.$columns
          .firstWhere((c) => jsonName(c.name) == use.column)
          .name;
      final sql = StringBuffer(
        'SELECT DISTINCT r.$column AS ref FROM ${t.actualTableName} r '
        'WHERE r.$column IS NOT NULL',
      );
      final variables = <Variable<Object>>[];
      if (use.ignoreLinkedOfSameSource) {
        sql.write(
          ' AND NOT EXISTS (SELECT 1 FROM sync_records s WHERE s.id = r.id '
          "AND s.source_id = ? AND s.state = 'linked')",
        );
        variables.add(Variable.withString(sourceId));
      }
      final rows = await _db
          .customSelect(sql.toString(), variables: variables)
          .get();
      used.addAll(rows.map((r) => r.read<String>('ref')));
    }
    return used;
  }

  Future<void> _write(
    String sourceId,
    SyncTarget target,
    SyncTargetPlan<DataClass> plan,
    DateTime now,
  ) async {
    final table = exportTableOf(target.tableKey);
    final t = table.table(_db);
    if (plan.inserts.isNotEmpty) {
      var next = target.ordered ? await _nextSortOrder(t.actualTableName) : 0;
      for (final r in plan.inserts) {
        final json = {...table.rowJson(r.row)};
        if (target.ordered) json['sortOrder'] = next++;
        await _db.into(t).insert(table.fromJson(json) as Insertable<DataClass>);
      }
    }
    for (final r in plan.updates) {
      final json = {...table.rowJson(r.row)};
      final id = json['id']! as String;
      final current =
          await (_db.select(t)..where(
                (_) => (t.$primaryKey.single as GeneratedColumn<String>).equals(
                  id,
                ),
              ))
              .getSingle();
      final old = table.rowJson(current);
      for (final keep in const ['createdAt', 'sortOrder', 'archived']) {
        if (old.containsKey(keep)) json[keep] = old[keep];
      }
      json['updatedAt'] = now.toIso8601String();
      await table.upsert(_db, table.fromJson(json));
    }
    final existing = {
      for (final r
          in await (_db.select(_db.syncRecords)..where(
                (r) =>
                    r.sourceId.equals(sourceId) & r.target.equals(target.key),
              ))
              .get())
        r.recordId,
    };
    for (final w in plan.records) {
      final id = syncLocalId(sourceId, target.key, w.recordId);
      final columns = SyncRecordsCompanion(
        updatedAt: Value(now),
        state: Value(w.state),
        baseline: Value(w.baseline),
        goneUpstream: Value(w.goneUpstream),
      );
      if (existing.contains(w.recordId)) {
        await (_db.update(
          _db.syncRecords,
        )..where((r) => r.id.equals(id))).write(columns);
      } else {
        await _db
            .into(_db.syncRecords)
            .insert(
              columns.copyWith(
                id: Value(id),
                createdAt: Value(now),
                sourceId: Value(sourceId),
                target: Value(target.key),
                recordId: Value(w.recordId),
              ),
            );
      }
    }
  }

  Future<int> _nextSortOrder(String tableName) async {
    final row = await _db
        .customSelect('SELECT MAX(sort_order) AS m FROM $tableName')
        .getSingle();
    final max = row.readNullable<int>('m');
    return max == null ? 0 : max + 1;
  }
}
