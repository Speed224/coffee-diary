import 'dart:convert';
import 'dart:typed_data';

import 'sync_ids.dart';
import 'sync_targets.dart';

// The manifest and dataset files of a source (ADR-0043, spec §3). Pure Dart:
// the envelope, ids and field whitelist. Row rules live in sync_rows.dart.

/// The manifest format this app reads.
const int syncFormatVersion = 1;

/// Largest manifest accepted.
const int maxManifestBytes = 64 << 10;

/// Largest dataset file accepted.
const int maxDatasetBytes = 1 << 20;

/// Most datasets in a manifest.
const int maxDatasets = 100;

/// Most records in a dataset.
const int maxRecords = 5000;

/// A file that does not follow the format. [where] points at the place,
/// e.g. `waters#panna.tdsMgL`.
class SyncFormatException implements Exception {
  /// Creates the exception.
  const SyncFormatException(this.where, this.why);

  /// Where: dataset id, record id and field.
  final String where;

  /// What is wrong (developer text, shown as detail).
  final String why;

  @override
  String toString() => '$where: $why';
}

/// The manifest is newer than this app reads.
class NewerFormatException implements Exception {
  /// Creates the exception.
  const NewerFormatException();
}

/// One line of a manifest.
class SyncDatasetEntry {
  /// Creates an entry.
  const SyncDatasetEntry({
    required this.id,
    required this.target,
    required this.path,
    required this.schemaVersion,
    required this.version,
  });

  /// Dataset id (record-id shape).
  final String id;

  /// The target key; unknown targets are ignored.
  final String target;

  /// Relative path of the file.
  final String path;

  /// Record schema of the file.
  final int schemaVersion;

  /// Content version (cache buster).
  final int version;
}

/// A parsed `manifest.json`.
class SyncManifest {
  /// Creates a manifest.
  const SyncManifest({required this.name, required this.datasets});

  /// Informational name.
  final String? name;

  /// The datasets, in file order.
  final List<SyncDatasetEntry> datasets;
}

/// A parsed dataset file.
class SyncDataset {
  /// Creates a dataset.
  const SyncDataset({required this.entry, required this.records});

  /// The manifest line it was read for.
  final SyncDatasetEntry entry;

  /// The records (each with `id`), in file order.
  final List<Map<String, Object?>> records;
}

final RegExp _pathPattern = RegExp(r'^[a-z0-9/_.-]+\.json$');

Map<String, Object?> _object(Uint8List bytes, String where) {
  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw SyncFormatException(where, 'not JSON');
  }
  if (decoded is! Map<String, Object?>) {
    throw SyncFormatException(where, 'not an object');
  }
  return decoded;
}

int _positiveInt(Object? value, String where) => value is int && value >= 1
    ? value
    : throw SyncFormatException(where, 'not a positive integer');

/// Reads a manifest. Throws [SyncFormatException], or
/// [NewerFormatException] for a `formatVersion` this app does not read.
SyncManifest parseManifest(Uint8List bytes) {
  const where = 'manifest';
  final json = _object(bytes, where);
  if (json['format'] != 'coffee-diary-sync') {
    throw const SyncFormatException(where, 'not a coffee-diary-sync file');
  }
  if (_positiveInt(json['formatVersion'], '$where.formatVersion') >
      syncFormatVersion) {
    throw const NewerFormatException();
  }
  final list = json['datasets'];
  if (list is! List || list.length > maxDatasets) {
    throw const SyncFormatException('$where.datasets', 'not a list (max 100)');
  }
  final ids = <String>{};
  final datasets = <SyncDatasetEntry>[];
  for (final (i, raw) in list.indexed) {
    final at = '$where.datasets[$i]';
    if (raw is! Map<String, Object?>) {
      throw SyncFormatException(at, 'not an object');
    }
    final id = raw['id'];
    if (id is! String || !syncRecordIdPattern.hasMatch(id) || !ids.add(id)) {
      throw SyncFormatException(at, 'bad or duplicate id');
    }
    final target = raw['target'];
    final path = raw['path'];
    if (target is! String) throw SyncFormatException(id, 'no target');
    if (path is! String ||
        !_pathPattern.hasMatch(path) ||
        path.startsWith('/') ||
        path.split('/').contains('..')) {
      throw SyncFormatException(id, 'bad path');
    }
    datasets.add(
      SyncDatasetEntry(
        id: id,
        target: target,
        path: path,
        schemaVersion: _positiveInt(raw['schemaVersion'], '$id.schemaVersion'),
        version: _positiveInt(raw['version'], '$id.version'),
      ),
    );
  }
  final name = json['name'];
  return SyncManifest(name: name is String ? name : null, datasets: datasets);
}

/// Reads the dataset of [entry] for [target] (whose key is the entry's
/// target): the envelope, unique record ids, the field whitelist and the
/// required fields. Throws [SyncFormatException].
SyncDataset parseDataset(
  Uint8List bytes,
  SyncDatasetEntry entry,
  SyncTarget target,
) {
  final where = entry.id;
  final json = _object(bytes, where);
  if (json['format'] != 'coffee-diary-dataset') {
    throw SyncFormatException(where, 'not a coffee-diary-dataset file');
  }
  if (json['target'] != entry.target) {
    throw SyncFormatException(where, 'target differs from the manifest');
  }
  if (json['schemaVersion'] != entry.schemaVersion) {
    throw SyncFormatException(where, 'schemaVersion differs from the manifest');
  }
  final list = json['records'];
  if (list is! List || list.length > maxRecords) {
    throw SyncFormatException('$where.records', 'not a list (max 5000)');
  }
  final allowed = {'id', ...target.fields};
  final ids = <String>{};
  final records = <Map<String, Object?>>[];
  for (final (i, original) in list.indexed) {
    if (original is! Map<String, Object?>) {
      throw SyncFormatException('$where#$i', 'not an object');
    }
    final Map<String, Object?> raw;
    try {
      raw = target.upgrade?.call(original, entry.schemaVersion) ?? original;
    } on FormatException catch (e) {
      throw SyncFormatException('$where#$i', e.message);
    }
    final id = raw['id'];
    if (id is! String || !syncRecordIdPattern.hasMatch(id) || !ids.add(id)) {
      throw SyncFormatException('$where#$i', 'bad or duplicate id');
    }
    for (final key in raw.keys) {
      if (!allowed.contains(key)) {
        throw SyncFormatException('$where#$id.$key', 'unknown field');
      }
    }
    for (final key in target.required) {
      if (raw[key] == null) {
        throw SyncFormatException('$where#$id.$key', 'missing');
      }
    }
    records.add(raw);
  }
  return SyncDataset(entry: entry, records: records);
}
