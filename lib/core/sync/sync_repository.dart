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

  /// Streams the sources: the default first, then by name.
  Stream<List<SyncSource>> watchSources() => _db
      .select(_db.syncSources)
      .watch()
      .map(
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

  /// Throws [DuplicateNameException] when another source has [url].
  Future<void> _checkUnique(String url, {String? exceptId}) async {
    final same = await (_db.select(
      _db.syncSources,
    )..where((s) => s.baseUrl.equals(url))).get();
    if (same.any((s) => s.id != exceptId)) {
      throw const DuplicateNameException();
    }
  }

  /// Adds a source. Throws [ArgumentError] for a blank name,
  /// [FormatException] for an address that is not https and
  /// [DuplicateNameException] for an address already listed.
  Future<SyncSource> addSource({required String name, required String url}) =>
      _db.transaction(() async {
        final source = SyncSource(
          id: newId(),
          createdAt: _now().toUtc(),
          updatedAt: _now().toUtc(),
          name: requireName(name),
          baseUrl: normalizeSourceUrl(url),
          enabled: true,
        );
        await _checkUnique(source.baseUrl);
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

  /// Removes a source and its provenance; its rows stay as the user's.
  Future<void> removeSource(String id) =>
      (_db.delete(_db.syncSources)..where((s) => s.id.equals(id))).go();

  /// Adds the default source back (no-op when it exists).
  Future<void> addDefaultSource() => _db.seedDefaultSource();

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
