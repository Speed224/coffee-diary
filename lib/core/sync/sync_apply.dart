import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../export/export_tables.dart';
import 'sync_content.dart';
import 'sync_fetch.dart';
import 'sync_ids.dart';
import 'sync_plan.dart';
import 'sync_targets.dart';

// The write phase of a sync run (ADR-0043): loads what [planTarget] needs,
// plans and writes rows and provenance. Runs inside the engine's transaction.

/// Applies fetched sources to the database with the rules of [planTarget].
class SyncApplier {
  /// Creates the applier; [builtInLabels] as in `SyncEngine`.
  SyncApplier(this._db, {this.builtInLabels = const {}});

  final AppDatabase _db;

  /// Name keys that are always taken, per target key.
  final Map<String, Set<String>> builtInLabels;

  /// The write phase; call it inside a transaction. Per target (apply
  /// order), per source. Returns the counts per fetched source.
  Future<List<Map<SyncOutcome, int>>> apply(
    List<FetchedSource> fetched,
    Set<String> targetKeys,
    DateTime now,
  ) async {
    final counts = [for (final _ in fetched) <SyncOutcome, int>{}];
    for (final target in syncTargets) {
      if (!targetKeys.contains(target.key)) continue;
      for (final (i, f) in fetched.indexed) {
        if (!f.applies) continue;
        final plan = await _planOne(f, target);
        await _write(f.source.id, target, plan, now);
        for (final MapEntry(:key, :value) in plan.counts.entries) {
          counts[i][key] = (counts[i][key] ?? 0) + value;
        }
      }
    }
    for (final f in fetched) {
      if (!f.applies) continue;
      await (_db.update(_db.syncSources)
            ..where((s) => s.id.equals(f.source.id)))
          .write(SyncSourcesCompanion(lastSyncedAt: Value(now)));
    }
    return counts;
  }

  Future<SyncTargetPlan<DataClass>> _planOne(
    FetchedSource f,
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
