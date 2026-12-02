import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/repository_exceptions.dart';
import '../export/export_tables.dart';
import '../utils/fold.dart';
import '../utils/ids.dart';
import '../utils/text.dart';
import 'sync_content.dart';
import 'sync_ids.dart';
import 'sync_targets.dart';

/// The tag of a synced row that is still the source's: linked, present and
/// not edited (a used row keeps it until a sync releases it, Q1).
class SourceTag {
  /// Creates the tag.
  const SourceTag({required this.sourceName, this.goneUpstream = false});

  /// The source's name.
  final String sourceName;

  /// The record is no longer at the source.
  final bool goneUpstream;

  @override
  bool operator ==(Object other) =>
      other is SourceTag &&
      other.sourceName == sourceName &&
      other.goneUpstream == goneUpstream;

  @override
  int get hashCode => Object.hash(sourceName, goneUpstream);
}

/// Reads and writes sync sources, and the source tags of synced rows
/// (ADR-0043). Adding or editing a source never connects.
class SyncRepository {
  /// Creates a repository; [now] is injectable for tests.
  SyncRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  /// Streams the listed sources (not removed): the default first, then by
  /// name.
  Stream<List<SyncSource>> watchSources() =>
      (_db.select(
        _db.syncSources,
      )..where((s) => s.removed.equals(false))).watch().map(
        (list) => list
          ..sort((a, b) {
            if (a.id == defaultSourceId) return -1;
            if (b.id == defaultSourceId) return 1;
            return compareFolded(a.name, b.name);
          }),
      );

  /// Streams one source, or null.
  Stream<SyncSource?> watchSource(String id) => (_db.select(
    _db.syncSources,
  )..where((s) => s.id.equals(id))).watchSingleOrNull();

  /// The sources at [url], removed ones included.
  Future<List<SyncSource>> _at(String url) =>
      (_db.select(_db.syncSources)..where((s) => s.baseUrl.equals(url))).get();

  /// Throws [DuplicateNameException] when another listed source has [url].
  Future<void> _checkUnique(String url, {String? exceptId}) async {
    if ((await _at(url)).any((s) => !s.removed && s.id != exceptId)) {
      throw const DuplicateNameException();
    }
  }

  /// Lists a removed source again, with its released records.
  Future<void> _revive(String id, {String? name}) =>
      (_db.update(_db.syncSources)..where((s) => s.id.equals(id))).write(
        SyncSourcesCompanion(
          name: name == null ? const Value.absent() : Value(name),
          enabled: const Value(true),
          removed: const Value(false),
          updatedAt: Value(_now().toUtc()),
        ),
      );

  /// Moves the released records of every removed source at [url] to source
  /// [intoId] and deletes those sources: a record the user deleted stays
  /// deleted whichever source reads that address.
  Future<void> _adoptRemoved(String url, String intoId) async {
    for (final old in await _at(url)) {
      if (!old.removed || old.id == intoId) continue;
      final released =
          await (_db.select(_db.syncRecords)..where(
                (r) =>
                    r.sourceId.equals(old.id) &
                    r.state.equalsValue(SyncState.released),
              ))
              .get();
      for (final r in released) {
        await _db
            .into(_db.syncRecords)
            .insertOnConflictUpdate(
              r.copyWith(
                id: syncLocalId(intoId, r.target, r.recordId),
                sourceId: intoId,
              ),
            );
      }
      await (_db.delete(
        _db.syncSources,
      )..where((s) => s.id.equals(old.id))).go();
    }
  }

  /// Adds a source; an address the user removed before comes back with its
  /// released records. Throws [ArgumentError] for a blank name,
  /// [FormatException] for an address that is not https and
  /// [DuplicateNameException] for an address already listed.
  Future<SyncSource> addSource({required String name, required String url}) =>
      _db.transaction(() async {
        final baseUrl = normalizeSourceUrl(url);
        final cleanName = requireName(name);
        await _checkUnique(baseUrl);
        final removed = (await _at(baseUrl)).firstOrNull;
        if (removed != null) {
          await _revive(removed.id, name: cleanName);
          return (await (_db.select(
            _db.syncSources,
          )..where((s) => s.id.equals(removed.id))).getSingle());
        }
        final source = SyncSource(
          id: newId(),
          createdAt: _now().toUtc(),
          updatedAt: _now().toUtc(),
          name: cleanName,
          baseUrl: baseUrl,
          enabled: true,
          removed: false,
        );
        await _db.into(_db.syncSources).insert(source);
        return source;
      });

  /// Edits a source (same rules as [addSource]).
  Future<void> updateSource(
    String id, {
    required String name,
    required String url,
    required bool enabled,
  }) => _db.transaction(() async {
    final baseUrl = normalizeSourceUrl(url);
    await _checkUnique(baseUrl, exceptId: id);
    await _adoptRemoved(baseUrl, id);
    final changed =
        await (_db.update(
          _db.syncSources,
        )..where((s) => s.id.equals(id))).write(
          SyncSourcesCompanion(
            name: Value(requireName(name)),
            baseUrl: Value(baseUrl),
            enabled: Value(enabled),
            updatedAt: Value(_now().toUtc()),
          ),
        );
    if (changed == 0) throw const NotFoundException();
  });

  /// Turns a source on or off.
  Future<void> setEnabled(String id, bool enabled) =>
      (_db.update(_db.syncSources)..where((s) => s.id.equals(id))).write(
        SyncSourcesCompanion(
          enabled: Value(enabled),
          updatedAt: Value(_now().toUtc()),
        ),
      );

  /// Streams, per source id, how many of its records are still linked (the
  /// remove dialog: they stay as the user's).
  Stream<Map<String, int>> watchLinkedCounts() {
    final count = _db.syncRecords.id.count();
    final source = _db.syncRecords.sourceId;
    return (_db.selectOnly(_db.syncRecords)
          ..addColumns([source, count])
          ..where(_db.syncRecords.state.equalsValue(SyncState.linked))
          ..groupBy([source]))
        .watch()
        .map((rows) => {for (final r in rows) r.read(source)!: r.read(count)!});
  }

  /// Removes a source: its linked rows stay as the user's. Its released
  /// records, and the linked ones whose row the user deleted (released now),
  /// are kept on a hidden `removed` row while there are any, so adding the
  /// address again never re-adds them.
  Future<void> removeSource(String id) => _db.transaction(() async {
    final linked =
        await (_db.select(_db.syncRecords)..where(
              (r) =>
                  r.sourceId.equals(id) & r.state.equalsValue(SyncState.linked),
            ))
            .get();
    for (final r in linked) {
      final row = _db.syncRecords.id.equals(r.id);
      if (await _rowExists(r.target, r.id)) {
        await (_db.delete(_db.syncRecords)..where((_) => row)).go();
      } else {
        await (_db.update(_db.syncRecords)..where((_) => row)).write(
          SyncRecordsCompanion(
            state: const Value(SyncState.released),
            baseline: const Value(null),
            goneUpstream: const Value(false),
            updatedAt: Value(_now().toUtc()),
          ),
        );
      }
    }
    final kept = await (_db.select(
      _db.syncRecords,
    )..where((r) => r.sourceId.equals(id))).get();
    final source = _db.syncSources.id.equals(id);
    if (kept.isEmpty) {
      await (_db.delete(_db.syncSources)..where((_) => source)).go();
    } else {
      await (_db.update(_db.syncSources)..where((_) => source)).write(
        SyncSourcesCompanion(
          removed: const Value(true),
          updatedAt: Value(_now().toUtc()),
        ),
      );
    }
  });

  /// Whether the local row [rowId] of target [targetKey] exists.
  Future<bool> _rowExists(String targetKey, String rowId) async {
    final table = exportTableOf(syncTargetOf(targetKey).tableKey);
    final id = table.primaryKey(_db).single as GeneratedColumn<String>;
    final t = table.table(_db);
    return await (_db.selectOnly(t)
              ..addColumns([id])
              ..where(id.equals(rowId)))
            .getSingleOrNull() !=
        null;
  }

  /// Adds the default source back (no-op when it is listed), with the
  /// released records of a removed source at its address.
  Future<void> addDefaultSource() => _db.transaction(() async {
    final old = await (_db.select(
      _db.syncSources,
    )..where((s) => s.id.equals(defaultSourceId))).getSingleOrNull();
    if (old != null) {
      if (old.removed) await _revive(old.id);
      return;
    }
    await _db.seedDefaultSource();
    await _adoptRemoved(defaultSourceUrl, defaultSourceId);
  });

  /// Streams the tags of [targetKey]'s rows that are still their source's
  /// (linked, present, not edited), by local row id. Every other
  /// non-built-in row is "Yours".
  Stream<Map<String, SourceTag>> watchTags(String targetKey) {
    final target = syncTargetOf(targetKey);
    final table = exportTableOf(target.tableKey);
    final t = table.table(_db);
    final query = _db.customSelect(
      'SELECT r.id AS id, r.baseline AS baseline, '
      'r.gone_upstream AS gone, s.name AS source '
      'FROM sync_records r JOIN sync_sources s ON s.id = r.source_id '
      "WHERE r.target = ? AND r.state = 'linked'",
      variables: [Variable.withString(targetKey)],
      readsFrom: {_db.syncRecords, _db.syncSources, t},
    );
    final same = SyncContentEquality(_db, table);
    return query.watch().asyncMap((links) async {
      if (links.isEmpty) return const <String, SourceTag>{};
      final id = table.primaryKey(_db).single as GeneratedColumn<String>;
      final ids = [for (final l in links) l.read<String>('id')];
      final rows = <String, DataClass>{};
      for (var i = 0; i < ids.length; i += 500) {
        final chunk = ids.sublist(
          i,
          i + 500 > ids.length ? ids.length : i + 500,
        );
        for (final row in await (_db.select(
          t,
        )..where((_) => id.isIn(chunk))).get()) {
          rows['${table.rowJson(row)['id']}'] = row;
        }
      }
      return {
        for (final l in links)
          if (rows[l.read<String>('id')] case final row?
              when same(syncContent(table, row), l.read<String?>('baseline')))
            l.read<String>('id'): SourceTag(
              sourceName: l.read<String>('source'),
              goneUpstream: l.read<bool>('gone'),
            ),
      };
    });
  }
}
