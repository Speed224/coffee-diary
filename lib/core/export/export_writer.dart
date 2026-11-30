import 'dart:convert';
import 'dart:io';

import '../db/app_database.dart';
import '../photos/photo_store.dart';
import '../settings/app_settings.dart';
import 'app_version.dart';
import 'export_tables.dart';

/// Rows read per query while writing a table.
const int exportPageSize = 500;

/// What [ExportWriter.write] produced.
class ExportedData {
  /// Creates the result.
  const ExportedData({required this.counts, required this.photos});

  /// Row count per table key.
  final Map<String, int> counts;

  /// The photo paths the file references (all exist on disk), sorted.
  final List<String> photos;
}

/// Writes `data.json` (ADR-0010): one compact row per line, tables in
/// [exportTables] order, rows ordered by primary key, so two exports of the
/// same data with the same clock are byte-identical. A photo column whose file
/// is missing (or all of them without a [PhotoStore]) is written as null.
class ExportWriter {
  /// Creates a writer; [now] is injectable for tests.
  ExportWriter(this._db, {this._photos, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final PhotoStore? _photos;
  final DateTime Function() _now;

  /// Writes data.json to [file], streaming each table in pages inside one
  /// transaction (a consistent snapshot); returns the row count per table key.
  Future<Map<String, int>> writeDataJson(
    File file,
    AppSettings settings,
  ) async => (await write(file, settings)).counts;

  /// Like [writeDataJson], and also returns the photo paths written.
  Future<ExportedData> write(File file, AppSettings settings) async {
    final sink = file.openWrite(encoding: utf8);
    final counts = <String, int>{};
    final photos = <String>{};
    try {
      final exportedAt = DateTime.fromMillisecondsSinceEpoch(
        _now().millisecondsSinceEpoch,
        isUtc: true,
      ).toIso8601String();
      sink.write(
        '{"format":"coffee-diary","schemaVersion":${_db.schemaVersion},'
        '"exportedAt":${jsonEncode(exportedAt)},'
        '"appVersion":${jsonEncode(appVersion)},\n'
        '"settings":${jsonEncode(settings.toJson())},\n',
      );
      await _db.transaction(() async {
        var first = true;
        for (final table in exportTables) {
          sink.write(first ? '"${table.key}":[' : ',\n"${table.key}":[');
          first = false;
          counts[table.key] = await _writeRows(sink, table, photos);
        }
      });
      sink.write('\n}\n');
      await sink.flush();
    } finally {
      await sink.close();
    }
    return ExportedData(counts: counts, photos: photos.toList()..sort());
  }

  Future<int> _writeRows(
    IOSink sink,
    ExportTable table,
    Set<String> photos,
  ) async {
    final photoKeys = {for (final c in photoColumnsOf(table)) c.jsonKey};
    var count = 0;
    while (true) {
      final rows = await table.page(_db, count, exportPageSize);
      for (final row in rows) {
        sink.write(count == 0 ? '\n' : ',\n');
        final json = table.rowJson(row);
        for (final key in photoKeys) {
          final path = json[key];
          if (path is! String) continue;
          if (await _photos?.exists(path) ?? false) {
            photos.add(path);
          } else {
            json[key] = null;
          }
        }
        sink.write(jsonEncode(json));
        count++;
      }
      if (rows.length < exportPageSize) break;
    }
    sink.write(count == 0 ? ']' : '\n]');
    return count;
  }
}
