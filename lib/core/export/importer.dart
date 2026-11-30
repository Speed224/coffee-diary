import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../catalog/catalog_repository.dart';
import '../db/app_database.dart';
import '../equipment/methods_repository.dart';
import '../settings/settings_repository.dart';
import 'export_tables.dart';
import 'import_exception.dart';
import 'import_reader.dart';

/// How an import combines the file with the phone's data.
enum ImportMode {
  /// Add what is new and keep the latest edit of each item.
  merge,

  /// Delete everything, then load the file (settings included).
  replace,
}

/// Applies an [ImportPlan] in one transaction (ADR-0020).
class Importer {
  /// Creates an importer; [cancelReminders] runs before a replace.
  Importer(this._db, {required this._cancelReminders});

  final AppDatabase _db;
  final Future<void> Function() _cancelReminders;

  /// Applies [plan]. Everything or nothing: any failure rolls back and throws
  /// [ImportException] (`failed`). Settings are written for replace only; the
  /// caller publishes them afterwards.
  Future<void> apply(ImportPlan plan, ImportMode mode) async {
    try {
      if (mode == ImportMode.replace) await _cancelReminders();
      await _db.transaction(() async {
        await _db.customStatement('PRAGMA defer_foreign_keys = ON');
        if (mode == ImportMode.replace) {
          await _replace(plan);
        } else {
          await _merge(plan);
        }
      });
    } on Exception catch (e) {
      debugPrint('Import failed: $e');
      throw const ImportException(ImportProblem.failed);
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
  Future<void> _merge(ImportPlan plan) async {
    final winners = <String, Set<String>>{};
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
          await table.upsert(_db, row);
          won.add(key);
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
