import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../photos/photo_store.dart';
import '../settings/app_settings.dart';
import '../utils/text.dart';
import 'export_tables.dart';
import 'import_exception.dart';

/// The only place that changes imported values (ADR-0020): what the app
/// itself would store, driven by the drift column metadata so a new column is
/// covered automatically.
///
/// - date-time columns become UTC ISO text; date-only columns the UTC
///   midnight of their UTC date;
/// - optional text columns without a converter: trimmed, blank becomes null;
/// - photo columns ([photoColumns]): a bare `data.json` carries no photos, so
///   they become null; in a ZIP ([keepPhotos]) a value must be a photo path;
/// - per-column hooks of the table ([ExportTable.columnNormalizers]).
///
/// Throws [ImportException] (`invalidData`) for a row that is not an object
/// or a date that does not parse. Returns a new map.
Map<String, dynamic> normalizeRow(
  AppDatabase db,
  ExportTable table,
  Object? raw,
  int index, {
  bool keepPhotos = false,
}) {
  if (raw is! Map) {
    throw ImportException(
      ImportProblem.invalidData,
      table: table.key,
      row: '#$index',
    );
  }
  final json = <String, dynamic>{
    for (final e in raw.entries) '${e.key}': e.value,
  };
  final dateOnly = dateOnlyColumns[table.key] ?? const <String>{};
  final photos = {for (final c in photoColumnsOf(table)) c.jsonKey};
  for (final column in table.table(db).$columns) {
    final name = jsonName(column.name);
    if (!json.containsKey(name)) continue;
    final custom = table.columnNormalizers[name];
    final value = json[name];
    try {
      if (photos.contains(name)) {
        json[name] = keepPhotos ? _photoPath(value) : null;
      } else if (custom != null) {
        json[name] = custom(value);
      } else if (column.type == DriftSqlType.dateTime) {
        json[name] = _date(value, dateOnly: dateOnly.contains(name));
      } else if (column.type == DriftSqlType.string &&
          column.$nullable &&
          column is! GeneratedColumnWithTypeConverter &&
          value is String) {
        json[name] = blankToNull(value);
      }
    } on FormatException {
      throw ImportException(
        ImportProblem.invalidData,
        table: table.key,
        row: _rowId(db, table, json, index),
      );
    }
  }
  return json;
}

/// A photo path as stored: null, or a string of the photo shape.
String? _photoPath(Object? value) {
  if (value == null) return null;
  if (value is String && PhotoStore.pathPattern.hasMatch(value)) return value;
  throw FormatException('bad photo path', value);
}

/// The key of a row for error messages: its primary key, else `#index`.
String rowId(AppDatabase db, ExportTable table, Object? json, int index) =>
    json is Map<String, dynamic> ? _rowId(db, table, json, index) : '#$index';

String _rowId(
  AppDatabase db,
  ExportTable table,
  Map<String, dynamic> json,
  int index,
) {
  final names = table.keyNames(db);
  return names.every((n) => json[n] != null)
      ? table.keyOfJson(db, json)
      : '#$index';
}

final RegExp _zone = RegExp(r'(Z|[+-]\d{2}(:?\d{2})?)$', caseSensitive: false);

/// [text] with a `Z` added when it has no zone, so a hand-written
/// `2026-02-21` means that day in UTC on every phone, not in the local zone.
String _withZone(String text) {
  final time = text.indexOf(RegExp('[T ]'));
  if (time < 0) return '${text}T00:00:00Z';
  return _zone.hasMatch(text.substring(time)) ? text : '${text}Z';
}

Object? _date(Object? value, {required bool dateOnly}) {
  if (value == null) return null;
  final parsed = value is String ? DateTime.tryParse(_withZone(value)) : null;
  if (parsed == null) throw FormatException('bad date', value);
  final utc = parsed.toUtc();
  return (dateOnly ? DateTime.utc(utc.year, utc.month, utc.day) : utc)
      .toIso8601String();
}

/// Settings as the app would hold them: [AppSettings.fromJson] (never throws,
/// unknown or out-of-range values fall back to the default) and the shared
/// supported-locale rule. [raw] that is not an object gives the defaults.
AppSettings normalizeImportedSettings(Object? raw) => normalizeSettings(
  AppSettings.fromJson(
    raw is Map ? {for (final e in raw.entries) '${e.key}': e.value} : const {},
  ),
);
