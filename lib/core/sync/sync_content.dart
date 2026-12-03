import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../equipment/brew_field.dart';
import '../equipment/brew_values.dart';
import '../equipment/built_in_method.dart';
import '../export/export_tables.dart';
import '../export/import_exception.dart';
import '../export/import_normalizer.dart';
import 'sync_format.dart';
import 'sync_ids.dart';
import 'sync_plan.dart';
import 'sync_targets.dart';

// Rows from dataset records and their content (ADR-0043, spec §3.3). One path
// for the engine and the data-file test: record → row JSON → normalizeRow →
// ExportTable.fromJson → ExportTable.checkRow, the import's own rules.

/// Export keys that are not content: identity, timestamps and the user's
/// order and archive flag (reordering or archiving is not an edit).
const Set<String> nonContentKeys = {
  'id',
  'createdAt',
  'updatedAt',
  'sortOrder',
  'archived',
};

/// The content of [row] of [table]: its export JSON without
/// [nonContentKeys], keys in column order. Compare two contents with
/// [SyncContentEquality], never as strings: a baseline written before a
/// column existed lacks its key.
String syncContent(ExportTable table, DataClass row) {
  final json = table.rowJson(row)
    ..removeWhere((key, _) => nonContentKeys.contains(key));
  return jsonEncode(json);
}

/// Whether two contents of one table are the same content: compared decoded,
/// a key missing on either side counts as the column's absent value (null or
/// its constant default), so a schema bump never turns a baseline into an
/// edit (CONVENTIONS "Data").
class SyncContentEquality {
  /// The equality for [table]'s columns in [db].
  SyncContentEquality(AppDatabase db, ExportTable table)
    : _absentValues = {
        for (final c in table.table(db).$columns) jsonName(c.name): _absent(c),
      };

  final Map<String, Object?> _absentValues;

  /// Whether [a] and [b] (`syncContent` strings) hold the same content; a
  /// null [b] (no baseline) never does.
  bool call(String a, String? b) {
    if (b == null) return false;
    if (a == b) return true;
    final x = jsonDecode(a) as Map<String, Object?>;
    final y = jsonDecode(b) as Map<String, Object?>;
    for (final key in {...x.keys, ...y.keys}) {
      if (nonContentKeys.contains(key)) continue;
      final va = x.containsKey(key) ? x[key] : _absentValues[key];
      final vb = y.containsKey(key) ? y[key] : _absentValues[key];
      if (!_jsonEquals(va, vb)) return false;
    }
    return true;
  }
}

bool _jsonEquals(Object? a, Object? b) => switch ((a, b)) {
  (final List<Object?> x, final List<Object?> y) =>
    x.length == y.length &&
        [for (var i = 0; i < x.length; i++) i]
            .every((i) => _jsonEquals(x[i], y[i])),
  (final Map<String, Object?> x, final Map<String, Object?> y) =>
    x.length == y.length &&
        x.keys.every((k) => y.containsKey(k) && _jsonEquals(x[k], y[k])),
  _ => a == b,
};

/// The stored value of a column that a record leaves out: null, or the
/// column's constant default.
Object? _absent(GeneratedColumn<Object> column) {
  if (column.$nullable) return null;
  final fallback = column.defaultValue;
  return fallback is Constant ? fallback.value : null;
}

/// The local row of dataset [record] for [target] from source [sourceId],
/// with id [localId], stamped [now] and at [sortOrder] (ordered targets).
///
/// Throws [ArgumentError], [RangeError], [TypeError], [FormatException] or
/// an `ImportException` when the record breaks a rule (the caller reports
/// the dataset as invalid).
DataClass buildSyncRow(
  AppDatabase db,
  SyncTarget target,
  Map<String, Object?> record, {
  required String sourceId,
  required String localId,
  required DateTime now,
  int sortOrder = 0,
}) {
  target.recordCheck?.call(record);
  final table = exportTableOf(target.tableKey);
  final stamp = now.toUtc().toIso8601String();
  final json = <String, Object?>{
    for (final c in table.table(db).$columns) jsonName(c.name): _absent(c),
    ...target.fixed,
    for (final e in record.entries)
      if (e.key != 'id') e.key: e.value,
    'id': localId,
    'createdAt': stamp,
    'updatedAt': stamp,
    if (target.ordered) ...{'sortOrder': sortOrder, 'archived': false},
  };
  for (final MapEntry(key: field, value: refTarget) in target.refs.entries) {
    json[field] = resolveSyncRef(sourceId, refTarget, json[field]);
  }
  final row = table.fromJson(normalizeRow(db, table, json, 0));
  table.checkRow(row);
  return row;
}

/// The local id a record's reference [value] points at: an id with `:` is a
/// built-in id (`method:v60`) and stays; a record id becomes the local id of
/// that record of the same source. Throws [ArgumentError].
String resolveSyncRef(String sourceId, String refTarget, Object? value) {
  if (value is! String) throw ArgumentError.value(value, 'ref', 'not text');
  if (value.contains(':')) return value;
  if (!syncRecordIdPattern.hasMatch(value)) {
    throw ArgumentError.value(value, 'ref', 'not a record id');
  }
  return syncLocalId(sourceId, refTarget, value);
}

/// A recipe carries only the values its method shows (the dose always) and
/// plans only the bloom water and pours the method has (ADR-0047).
/// Throws [ArgumentError].
void checkRecipeFits(Recipe recipe, Set<BrewField> methodFields) {
  final plan = recipe.pourPlan;
  if (plan.only(methodFields) != plan) {
    throw ArgumentError.value(plan, 'pourGrams', 'not shown by the method');
  }
  final extra = recipe.values.present.difference({
    ...methodFields,
    ...BrewField.alwaysOnFields,
  });
  if (extra.isNotEmpty) {
    throw ArgumentError.value(
      extra.map((f) => f.name).join(','),
      'fields',
      'not shown by the method',
    );
  }
}

/// The name key of [json] (a row's export JSON) for [target]: its
/// `nameFields` values, each through [syncNameKey], joined with `|`.
String syncRowNameKey(SyncTarget target, Map<String, Object?> json) =>
    [for (final f in target.nameFields) syncNameKey('${json[f] ?? ''}')]
        .join('|');

/// The fields of the method a recipe row points at, when known now: a
/// built-in method's defaults, or a method of the same run in [methods]
/// (local id to fields). Null for anything else.
Set<BrewField>? _methodFields(
  String methodId,
  Map<String, Set<BrewField>> methods,
) {
  if (methodId.startsWith(builtInMethodPrefix)) {
    final key = methodId.substring(builtInMethodPrefix.length);
    return BuiltInMethod.values.asNameMap()[key]?.fields;
  }
  return methods[methodId];
}

/// Builds every record of [dataset] for [target] from source [sourceId]
/// ([buildSyncRow]); recipes are checked against the fields of their method
/// when it is a built-in or in [methods] (local id to fields; methods of the
/// run add theirs). Throws [SyncFormatException] naming the record and the
/// rule it breaks: one bad record makes the whole dataset invalid.
List<UpstreamRecord<DataClass>> upstreamRecords(
  AppDatabase db,
  SyncDataset dataset,
  SyncTarget target, {
  required String sourceId,
  required DateTime now,
  Map<String, Set<BrewField>>? methods,
}) {
  final table = exportTableOf(target.tableKey);
  final out = <UpstreamRecord<DataClass>>[];
  for (final record in dataset.records) {
    final id = record['id']! as String;
    final localId = syncLocalId(sourceId, target.key, id);
    final DataClass row;
    try {
      row = buildSyncRow(
        db,
        target,
        record,
        sourceId: sourceId,
        localId: localId,
        now: now,
      );
      if (row case final Recipe recipe) {
        final fields = _methodFields(recipe.methodId, methods ?? const {});
        if (fields != null) checkRecipeFits(recipe, fields);
      }
      if (row case final BrewMethod method) methods?[localId] = method.fields;
    } on ArgumentError catch (e) {
      throw SyncFormatException(
        '${dataset.entry.id}#$id',
        '${e.name ?? ''} ${e.message}'.trim(),
      );
    } on TypeError {
      throw SyncFormatException('${dataset.entry.id}#$id', 'wrong type');
    } on FormatException catch (e) {
      throw SyncFormatException('${dataset.entry.id}#$id', e.message);
    } on ImportException {
      throw SyncFormatException('${dataset.entry.id}#$id', 'invalid value');
    }
    out.add(
      UpstreamRecord(
        recordId: id,
        row: row,
        content: syncContent(table, row),
        nameKey: syncRowNameKey(target, table.rowJson(row)),
      ),
    );
  }
  return out;
}
