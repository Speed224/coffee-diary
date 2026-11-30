import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../settings/app_settings.dart';
import 'export_migrations.dart';
import 'export_tables.dart';
import 'import_checks.dart';
import 'import_exception.dart';
import 'import_normalizer.dart';
import 'zip.dart';

/// Largest `data.json` accepted (about 50,000 brews).
const int maxDataJsonBytes = 32 << 20;

/// Largest photo accepted in a backup (M7).
const int maxPhotoBytes = 25 << 20;

/// Most entries a backup ZIP may have.
const int maxEntries = 20000;

/// The ZIP entry that holds the data.
const String dataJsonEntry = 'data.json';

/// The only photo entry names an import looks at (M7); every other name,
/// `__MACOSX/` included, is ignored. Names are never used as paths.
final RegExp photoEntryName = RegExp(
  r'^photos/[A-Za-z0-9_-]{1,64}\.(jpg|jpeg|png)$',
);

/// Whether an import looks at the ZIP entry [name] at all: `data.json` or a
/// photo with a plain file name. Anything else (`../x`, `/abs`, `__MACOSX/`)
/// is ignored and never touches the file system.
bool isBackupEntryName(String name) =>
    name == dataJsonEntry || photoEntryName.hasMatch(name);

/// A fully read, normalized and checked backup, ready to apply.
class ImportPlan {
  /// Creates a plan.
  const ImportPlan({
    required this.sourceSchemaVersion,
    required this.exportedAt,
    required this.appVersion,
    required this.settings,
    required this.rows,
  });

  /// The `schemaVersion` the file had before migration.
  final int sourceSchemaVersion;

  /// When the file was made, if it says.
  final DateTime? exportedAt;

  /// The app version that made the file, if it says.
  final String? appVersion;

  /// The file's settings, normalized.
  final AppSettings settings;

  /// The rows by [ExportTable.key], normalized and checked.
  final Map<String, List<DataClass>> rows;

  /// How many rows table [key] has.
  int count(String key) => rows[key]?.length ?? 0;
}

/// Reads, migrates, normalizes and checks a backup file (ADR-0020). Never
/// writes.
class ImportReader {
  /// Creates a reader; [db] is only used for column metadata.
  ImportReader(this._db);

  final AppDatabase _db;

  /// Reads [file] (a backup ZIP or a bare `data.json`).
  ///
  /// The container, JSON and version steps run in a background isolate.
  /// Throws [ImportException] for any problem.
  Future<ImportPlan> read(File file) async {
    final path = file.path;
    final loaded = await Isolate.run(() => loadBackupJson(path));
    return _plan(loaded.json, loaded.version);
  }

  ImportPlan _plan(JsonMap json, int version) {
    final rows = <String, List<DataClass>>{};
    for (final table in exportTables) {
      final raw = json[table.key];
      if (raw != null && raw is! List) {
        throw ImportException(ImportProblem.invalidData, table: table.key);
      }
      final list = (raw as List?) ?? const [];
      final decoded = <DataClass>[];
      for (var i = 0; i < list.length; i++) {
        final map = normalizeRow(_db, table, list[i], i);
        try {
          decoded.add(table.fromJson(map));
        } on TypeError {
          throw _invalidRow(table, map, i);
        } on FormatException {
          throw _invalidRow(table, map, i);
        } on ArgumentError {
          throw _invalidRow(table, map, i);
        }
      }
      rows[table.key] = decoded;
    }
    checkPlanRows(_db, rows);
    final exportedAt = json['exportedAt'];
    final appVersion = json['appVersion'];
    return ImportPlan(
      sourceSchemaVersion: version,
      exportedAt: exportedAt is String ? DateTime.tryParse(exportedAt) : null,
      appVersion: appVersion is String ? appVersion : null,
      settings: normalizeImportedSettings(json['settings']),
      rows: rows,
    );
  }

  ImportException _invalidRow(
    ExportTable table,
    Map<String, dynamic> map,
    int index,
  ) => ImportException(
    ImportProblem.invalidData,
    table: table.key,
    row: rowId(_db, table, map, index),
  );
}

/// Opens the container, decodes and migrates `data.json`; runs in a
/// background isolate. Returns the migrated map and the file's own version.
Future<({JsonMap json, int version})> loadBackupJson(String path) async {
  final file = File(path);
  final Uint8List bytes;
  if (await _isZip(file)) {
    bytes = await _readDataJsonEntry(file);
  } else {
    bytes = await _readBareJson(file);
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(_withoutBom(bytes)));
  } on FormatException {
    throw const ImportException(ImportProblem.unreadable);
  }
  if (decoded is! Map) throw const ImportException(ImportProblem.unreadable);
  final json = <String, Object?>{
    for (final e in decoded.entries) '${e.key}': e.value,
  };
  if (json['format'] != 'coffee-diary') {
    throw const ImportException(ImportProblem.notBackup);
  }
  final version = json['schemaVersion'];
  if (version is! int || version < 1) {
    throw const ImportException(ImportProblem.notBackup);
  }
  if (version > AppDatabase.latestSchemaVersion) {
    throw ImportException(ImportProblem.newerVersion, version: version);
  }
  return (json: migrateExport(json, version), version: version);
}

Future<bool> _isZip(File file) async {
  final head = await _head(file, 4);
  return head.length == 4 &&
      head[0] == 0x50 &&
      head[1] == 0x4B &&
      head[2] == 0x03 &&
      head[3] == 0x04;
}

Future<List<int>> _head(File file, int count) async {
  final raf = await file.open();
  try {
    return await raf.read(count);
  } finally {
    await raf.close();
  }
}

Future<Uint8List> _readDataJsonEntry(File file) async {
  final ZipReader zip;
  try {
    zip = await ZipReader.open(file, maxEntries: maxEntries);
  } on ZipFormatException {
    throw const ImportException(ImportProblem.unreadable);
  } on ZipLimitException {
    throw const ImportException(ImportProblem.tooLarge);
  }
  try {
    final entry = zip.entries.where((e) => e.name == dataJsonEntry);
    if (entry.isEmpty) throw const ImportException(ImportProblem.notBackup);
    return await zip.read(entry.first, maxBytes: maxDataJsonBytes);
  } on ZipFormatException {
    throw const ImportException(ImportProblem.unreadable);
  } on ZipLimitException {
    throw const ImportException(ImportProblem.tooLarge);
  } finally {
    await zip.close();
  }
}

Future<Uint8List> _readBareJson(File file) async {
  if (await file.length() > maxDataJsonBytes) {
    throw const ImportException(ImportProblem.tooLarge);
  }
  final bytes = await file.readAsBytes();
  final body = _withoutBom(bytes);
  var i = 0;
  while (i < body.length && _isSpace(body[i])) {
    i++;
  }
  if (i >= body.length || body[i] != 0x7B) {
    throw const ImportException(ImportProblem.unreadable);
  }
  return bytes;
}

bool _isSpace(int b) => b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D;

Uint8List _withoutBom(Uint8List bytes) =>
    bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF
    ? Uint8List.sublistView(bytes, 3)
    : bytes;
