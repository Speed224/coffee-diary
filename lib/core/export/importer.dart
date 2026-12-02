import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../catalog/catalog_repository.dart';
import '../db/app_database.dart';
import '../equipment/methods_repository.dart';
import '../equipment/preset_waters.dart';
import '../equipment/water_params.dart';
import '../equipment/water_values.dart';
import '../photos/photo_janitor.dart';
import '../photos/photo_store.dart';
import '../settings/settings_repository.dart';
import 'export_tables.dart';
import 'import_exception.dart';
import 'import_reader.dart';
import 'zip.dart';

/// How an import combines the file with the phone's data.
enum ImportMode {
  /// Add what is new and keep the latest edit of each item.
  merge,

  /// Delete everything, then load the file (settings included).
  replace,
}

/// Applies an [ImportPlan] in one transaction (ADR-0020).
class Importer {
  /// Creates an importer; [cancelReminders] runs before a replace. With a
  /// [janitor] (its store is where photos go) a plan's photos are extracted;
  /// without one the plan must have none.
  Importer(this._db, {required this._cancelReminders, this._janitor});

  final AppDatabase _db;
  final Future<void> Function() _cancelReminders;
  final PhotoJanitor? _janitor;

  /// Applies [plan]. Everything or nothing: any failure rolls back and throws
  /// [ImportException] (`failed`). Settings are written for replace only; the
  /// caller publishes them afterwards.
  ///
  /// Photos: every photo the plan references is first extracted to a staging
  /// folder and checked (JPEG or PNG bytes); after the commit those of the
  /// rows written move into `photos/` (a file that exists is kept: photo files
  /// never change); unreferenced photos are then swept, in both modes.
  Future<void> apply(ImportPlan plan, ImportMode mode) async {
    final staging = await _stage(plan);
    Set<String> written;
    try {
      if (mode == ImportMode.replace) await _cancelReminders();
      written = await _db.transaction(() async {
        await _db.customStatement('PRAGMA defer_foreign_keys = ON');
        if (mode == ImportMode.replace) {
          await _replace(plan);
          return {
            for (final t in exportTables)
              ...photoPathsOf(t, plan.rows[t.key] ?? const <DataClass>[]),
          };
        }
        final photos = await _merge(plan);
        if (plan.sourceSchemaVersion >= presetWatersSchemaVersion) {
          await _dropUntouchedPresets(plan);
        }
        return photos;
      });
    } on Exception catch (e) {
      debugPrint('Import failed: $e');
      await _deleteStaging(staging);
      throw const ImportException(ImportProblem.failed);
    }
    await _finishPhotos(staging, written);
  }

  /// Extracts every photo of [plan] into a new `.staging-<ms>` folder; null
  /// when the plan has none. On failure the folder is removed.
  Future<Directory?> _stage(ImportPlan plan) async {
    if (plan.photos.isEmpty) return null;
    final store = _janitor?.store;
    final source = plan.source;
    if (store == null || source == null) {
      throw const ImportException(ImportProblem.failed);
    }
    final staging = Directory(
      '${store.dir.path}/${PhotoStore.stagingPrefix}'
      '${DateTime.now().millisecondsSinceEpoch}',
    );
    ZipReader? zip;
    try {
      await staging.create(recursive: true);
      zip = await ZipReader.open(File(source), maxEntries: maxEntries);
      for (final name in plan.photos.toList()..sort()) {
        final entries = zip.entries.where((e) => e.name == name);
        if (entries.isEmpty) {
          throw ImportException(
            ImportProblem.brokenReference,
            table: 'photos',
            row: name,
          );
        }
        final target = File('${staging.path}/${_baseName(name)}');
        await zip.extract(entries.first, target, maxBytes: maxPhotoBytes);
        if (!await _isImage(target)) {
          throw ImportException(
            ImportProblem.invalidData,
            table: 'photos',
            row: name,
          );
        }
      }
      return staging;
    } on ImportException {
      await _deleteStaging(staging);
      rethrow;
    } on ZipLimitException {
      await _deleteStaging(staging);
      throw const ImportException(ImportProblem.tooLarge);
    } on ZipFormatException {
      await _deleteStaging(staging);
      throw const ImportException(ImportProblem.unreadable);
    } on Exception catch (e) {
      debugPrint('Import staging failed: $e');
      await _deleteStaging(staging);
      throw const ImportException(ImportProblem.failed);
    } finally {
      await zip?.close();
    }
  }

  /// After the commit: moves the staged photos of [written] into place, drops
  /// the staging folder and sweeps. Best effort, nothing here fails the
  /// import (the data is already committed).
  Future<void> _finishPhotos(Directory? staging, Set<String> written) async {
    final janitor = _janitor;
    try {
      if (staging != null && janitor != null) {
        for (final path in written) {
          final staged = File('${staging.path}/${_baseName(path)}');
          if (!await staged.exists()) continue;
          final target = janitor.store.fileOf(path);
          if (await target.exists()) continue;
          await staged.rename(target.path);
        }
      }
    } on Exception catch (e) {
      debugPrint('Import photo move failed: $e');
    }
    await _deleteStaging(staging);
    await janitor?.sweep();
  }

  Future<void> _deleteStaging(Directory? staging) async {
    try {
      if (staging != null && await staging.exists()) {
        await staging.delete(recursive: true);
      }
    } on FileSystemException catch (e) {
      debugPrint('Import staging cleanup failed: $e');
    }
  }

  Future<void> _replace(ImportPlan plan) async {
    for (final table in exportTables.reversed) {
      await table.deleteAll(_db);
    }
    await _db.delete(_db.settingsTable).go();
    for (final table in exportTables) {
      final rows = plan.rows[table.key] ?? const <DataClass>[];
      for (var i = 0; i < rows.length; i += _insertChunk) {
        await table.insertAll(_db, rows.skip(i).take(_insertChunk));
      }
    }
    await SettingsRepository(_db).save(plan.settings);
    await CatalogRepository(_db).seedBuiltIns();
    await MethodsRepository(_db).seedBuiltIns();
  }

  /// Entity tables: insert what is new, upsert what the file edited more
  /// recently, keep the rest. Link tables follow their parent's outcome.
  /// Returns the photo paths of the rows written.
  Future<Set<String>> _merge(ImportPlan plan) async {
    final winners = <String, Set<String>>{};
    final photos = <String>{};
    for (final table in exportTables) {
      final rows = plan.rows[table.key] ?? const <DataClass>[];
      final link = table.link;
      if (link == null) {
        final device = await table.deviceStamps(_db);
        final won = winners[table.key] = {};
        for (final row in rows) {
          final key = table.keyOf(_db, row);
          final onDevice = device[key];
          if (onDevice != null && !_isNewer(table, row, onDevice)) continue;
          final kept = plan.photosIncluded
              ? row
              : await _withDevicePhotos(table, row, key);
          await table.upsert(_db, kept);
          won.add(key);
          photos.addAll(photoPathsOf(table, [kept]));
        }
      } else {
        final parents = winners[link.parentKey]!;
        await table.deleteWhere(_db, link.parentColumn, parents);
        final following = [
          for (final r in rows)
            if (parents.contains('${table.rowJson(r)[link.parentColumn]}')) r,
        ];
        for (var i = 0; i < following.length; i += _insertChunk) {
          await table.insertAll(_db, following.skip(i).take(_insertChunk));
        }
      }
    }
    return photos;
  }

  /// After a merge of a file that carries presets (v11+): deletes the
  /// device's preset waters the file did not keep. A preset goes when it is
  /// untouched (its content is still the compiled [PresetWater] data, whatever
  /// its `updatedAt`), no brew uses it, and the file either lacks it (deleted
  /// on the other phone) or has another water with the same name (the other
  /// phone skipped it for the user's own). ADR-0040 "merge reconciles
  /// untouched presets".
  Future<void> _dropUntouchedPresets(ImportPlan plan) async {
    final fileWaters = (plan.rows['waters'] ?? const <DataClass>[])
        .cast<Water>();
    final fileIds = {for (final w in fileWaters) w.id};
    final ids = {for (final p in PresetWater.values) presetWaterId(p): p};
    final device = await (_db.select(
      _db.waters,
    )..where((w) => w.id.isIn(ids.keys))).get();
    final used =
        await (_db.selectOnly(_db.brews, distinct: true)
              ..addColumns([_db.brews.waterId])
              ..where(_db.brews.waterId.isIn(ids.keys)))
            .map((r) => r.read(_db.brews.waterId))
            .get();
    final drop = [
      for (final w in device)
        if (_isUntouched(w, ids[w.id]!) &&
            !used.contains(w.id) &&
            (!fileIds.contains(w.id) ||
                fileWaters.any(
                  (f) =>
                      f.id != w.id &&
                      waterNameKey(f.name) == waterNameKey(w.name),
                )))
          w.id,
    ];
    if (drop.isEmpty) return;
    await (_db.delete(_db.waters)..where((w) => w.id.isIn(drop))).go();
  }

  /// Whether [w] still holds exactly what [p] seeded (sort order aside).
  static bool _isUntouched(Water w, PresetWater p) =>
      w.name == p.label &&
      w.brand == null &&
      w.kind == WaterKind.bottled &&
      w.notes == null &&
      !w.archived &&
      mapEquals(w.values, p.analysis);

  /// [row] with the photo paths the device has for [key]: a file without
  /// photos (bare `data.json`) must not wipe them (the sweep would delete the
  /// files). A row that is new on the device has none.
  Future<DataClass> _withDevicePhotos(
    ExportTable table,
    DataClass row,
    String key,
  ) async {
    final columns = photoColumnsOf(table).toList();
    if (columns.isEmpty) return row;
    final json = <String, dynamic>{...table.rowJson(row)};
    final id = table.primaryKey(_db).single as GeneratedColumn<String>;
    for (final c in columns) {
      final column = c.column(_db);
      final found =
          await (_db.selectOnly(table.table(_db))
                ..addColumns([column])
                ..where(id.equals(key)))
              .map((r) => r.read(column))
              .getSingleOrNull();
      json[c.jsonKey] = found;
    }
    return table.fromJson(json);
  }

  /// Whether the file row was edited strictly after the device row. Both
  /// sides are floored and compared at millisecond precision; sub-millisecond
  /// differences (the export may write microseconds) are ties. A tie keeps
  /// the device, so merging the same file twice is a no-op.
  bool _isNewer(ExportTable table, DataClass row, DateTime onDevice) {
    final updated = DateTime.parse('${table.rowJson(row)['updatedAt']}');
    return updated.millisecondsSinceEpoch > onDevice.millisecondsSinceEpoch;
  }
}

const int _insertChunk = 500;

String _baseName(String photoPath) =>
    photoPath.substring(photoPath.indexOf('/') + 1);

/// Whether [file] starts like a JPEG (`FF D8 FF`) or a PNG (`89 50 4E 47`).
Future<bool> _isImage(File file) async {
  final raf = await file.open();
  try {
    final head = await raf.read(4);
    final jpeg =
        head.length >= 3 &&
        head[0] == 0xFF &&
        head[1] == 0xD8 &&
        head[2] == 0xFF;
    final png =
        head.length >= 4 &&
        head[0] == 0x89 &&
        head[1] == 0x50 &&
        head[2] == 0x4E &&
        head[3] == 0x47;
    return jpeg || png;
  } finally {
    await raf.close();
  }
}
