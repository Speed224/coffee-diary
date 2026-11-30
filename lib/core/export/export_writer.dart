import 'dart:convert';
import 'dart:io';

import '../db/app_database.dart';
import '../settings/app_settings.dart';
import 'app_version.dart';
import 'export_tables.dart';

/// Rows read per query while writing a table.
const int exportPageSize = 500;

/// Writes `data.json` (ADR-0010): one compact row per line, tables in
/// [exportTables] order, rows ordered by primary key, so two exports of the
/// same data with the same clock are byte-identical.
class ExportWriter {
  /// Creates a writer; [now] is injectable for tests.
  ExportWriter(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  /// Writes data.json to [file], streaming each table in pages inside one
  /// transaction (a consistent snapshot); returns the row count per table key.
  Future<Map<String, int>> writeDataJson(
    File file,
    AppSettings settings,
  ) async {
    final sink = file.openWrite(encoding: utf8);
    final counts = <String, int>{};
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
          counts[table.key] = await _writeRows(sink, table);
        }
      });
      sink.write('\n}\n');
      await sink.flush();
    } finally {
      await sink.close();
    }
    return counts;
  }

  Future<int> _writeRows(IOSink sink, ExportTable table) async {
    var count = 0;
    while (true) {
      final rows = await table.page(_db, count, exportPageSize);
      for (final row in rows) {
        sink.write(count == 0 ? '\n' : ',\n');
        sink.write(jsonEncode(table.rowJson(row)));
        count++;
      }
      if (rows.length < exportPageSize) break;
    }
    sink.write(count == 0 ? ']' : '\n]');
    return count;
  }
}
