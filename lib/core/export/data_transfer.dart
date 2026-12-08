import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../brew/brews_repository.dart';
import '../catalog/catalog_repository.dart';
import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../photos/photo_janitor.dart';
import '../platform/file_transfer.dart';
import '../settings/app_settings.dart';
import '../stock/depletion.dart';
import '../stock/lots_repository.dart';
import 'brews_csv.dart';
import 'export_names.dart';
import 'export_tables.dart';
import 'export_writer.dart';
import 'import_exception.dart';
import 'import_reader.dart';
import 'importer.dart';
import 'zip.dart';

/// Where an export goes.
enum ExportDestination {
  /// The system share sheet.
  share,

  /// The system "save as" picker.
  saveAs,
}

/// Builds exports and applies imports; the one orchestrator the screens and
/// the automatic backup use (ADR-0018, ADR-0020, ADR-0021).
class DataTransfer {
  /// Creates the orchestrator. [tempDir] and [supportDir] come from
  /// `path_provider` (overridden in tests); [now] is injectable.
  DataTransfer({
    required this._db,
    required this._janitor,
    required this._files,
    required this._tempDir,
    required this._supportDir,
    required this._settings,
    required this._cancelReminders,
    required this._publishSettings,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final PhotoJanitor _janitor;
  final FileTransfer _files;
  final Future<Directory> Function() _tempDir;
  final Future<Directory> Function() _supportDir;
  final AppSettings Function() _settings;
  final Future<void> Function() _cancelReminders;
  final Future<void> Function(AppSettings) _publishSettings;
  final DateTime Function() _now;

  /// File name of the safety copy kept for Undo.
  static const String snapshotName = 'before-import.zip';

  /// Marker next to the safety copy: the import it undoes was a restore from
  /// the backup location (ADR-0053), so undoing it must hold the automatic
  /// backup. Device-local like the copy; replaced and deleted with it.
  static const String restoreMarkerName = 'before-import.restore';

  /// Folder of the temporary directory the automatic backup is built in.
  static const String backupBuildDir = 'backup';

  /// Writes `data.json` and zips it, with the photo files it references
  /// (stored, not compressed: they are JPEGs already), into [dir]/[fileName] (default: the E3
  /// backup name); the zip is assembled in a background isolate and moved
  /// into place when complete. Returns the file.
  Future<File> buildBackup({required Directory dir, String? fileName}) async {
    await dir.create(recursive: true);
    final name = fileName ?? backupFileName(_now());
    final json = File('${dir.path}/$name.json');
    final part = File('${dir.path}/$name.part');
    final target = File('${dir.path}/$name');
    try {
      final written = await ExportWriter(
        _db,
        photos: _janitor.store,
        now: _now,
      ).write(json, _settings());
      await _zipInIsolate(json.path, part.path, _now().millisecondsSinceEpoch, [
        for (final p in written.photos) (p, _janitor.store.fileOf(p).path),
      ]);
      await part.rename(target.path);
    } finally {
      for (final f in [json, part]) {
        if (f.existsSync()) await f.delete();
      }
    }
    return target;
  }

  /// Builds the user-facing backup ZIP in `<temp>/exports/` under the E3 name
  /// (the exports directory is emptied first, see [newExportFile]).
  Future<File> buildBackupExport() async {
    final target = await newExportFile(backupFileName(_now()));
    return buildBackup(
      dir: target.parent,
      fileName: target.uri.pathSegments.last,
    );
  }

  /// [items] without repeats (by id), first occurrence kept.
  static List<CatalogItem> _union(List<CatalogItem> items) => [
    for (final id in {for (final i in items) i.id})
      items.firstWhere((i) => i.id == id),
  ];

  /// Writes every brew, oldest first, to a new CSV export file.
  Future<File> buildBrewsCsv(AppLocalizations l10n) async {
    final file = await newExportFile(brewsCsvFileName(_now()));
    final brews = BrewsRepository(
      _db,
      DepletionService(LotsRepository(_db), _db, autoArchive: () => false),
    );
    final catalog = CatalogRepository(_db);
    final entries = (await brews.watchDiary().first).reversed;
    final coffeeItems = await catalog.itemsByOwner(CatalogLink.coffees);
    final flavors = await catalog.itemsByOwner(CatalogLink.ratings);
    final origins = <String, List<CoffeeOrigin>>{};
    for (final o in await _db.select(_db.coffeeOrigins).get()) {
      (origins[o.coffeeId] ??= []).add(o);
    }
    final sink = file.openWrite();
    try {
      await writeBrewsCsv(sink, [
        for (final e in entries)
          BrewCsvRow(
            entry: e,
            coffeeItems: _union([
              for (final id in e.coffeeIds) ...?coffeeItems[id],
            ]),
            origins: [for (final id in e.coffeeIds) ...?origins[id]],
            flavors: flavors[e.brew.id] ?? const [],
          ),
      ], l10n);
    } finally {
      await sink.close();
    }
    return file;
  }

  /// Empties `<temp>/exports/` and returns `<temp>/exports/<fileName>` (not
  /// created). The only code that prepares that directory: the share target
  /// may still read the previous file until the next export starts.
  Future<File> newExportFile(String fileName) async {
    final dir = Directory('${(await _tempDir()).path}/exports');
    if (dir.existsSync()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    return File('${dir.path}/$fileName');
  }

  /// Shares or saves [file]; true when shared, or when saved (false = the
  /// user cancelled). [text] travels with a share only (a coffee import
  /// link); a save ignores it.
  Future<bool> deliver(
    File file,
    ExportDestination to,
    String mimeType, {
    String? text,
  }) async {
    switch (to) {
      case ExportDestination.share:
        await _files.share(file, mimeType: mimeType, text: text);
        return true;
      case ExportDestination.saveAs:
        return _files.saveAs(
          file,
          fileName: file.uri.pathSegments.last,
          mimeType: mimeType,
        );
    }
  }

  /// Reads, migrates, normalizes and checks [file]; never writes.
  Future<ImportPlan> readImport(File file) => ImportReader(_db).read(file);

  Future<File> _snapshotFile() async =>
      File('${(await _supportDir()).path}/safety/$snapshotName');

  Future<File> _restoreMarker() async =>
      File('${(await _supportDir()).path}/safety/$restoreMarkerName');

  Importer get _importer =>
      Importer(_db, cancelReminders: _cancelReminders, janitor: _janitor);

  /// Keeps a safety copy of the current data, then applies [plan]. The copy
  /// replaces the previous one only when the import succeeds, and with it the
  /// restore marker: set when [restore] (the plan came from the backup
  /// location, see [undoLastImport]). A replace also publishes the file's
  /// settings.
  Future<void> applyImport(
    ImportPlan plan,
    ImportMode mode, {
    bool restore = false,
  }) async {
    final target = await _snapshotFile();
    final fresh = await buildBackup(
      dir: target.parent,
      fileName: '$snapshotName.new',
    );
    var applied = false;
    try {
      await _importer.apply(plan, mode);
      applied = true;
    } finally {
      if (applied) {
        await fresh.rename(target.path);
        final marker = await _restoreMarker();
        if (restore) {
          await marker.writeAsString('');
        } else if (marker.existsSync()) {
          await marker.delete();
        }
      } else if (fresh.existsSync()) {
        await fresh.delete();
      }
    }
    // A paused automatic backup stays paused (ADR-0041, amended 2026-12-03):
    // the import may be the demo, and only the user resumes it.
    if (mode == ImportMode.replace) await _publishSettings(plan.settings);
  }

  /// Deletes the local data (ADR-0041): cancels the reminders; deletes every
  /// row and seeds what a new install has, in one transaction (a failure
  /// leaves the data untouched); deletes the photos, the backup build copy
  /// and the import safety copy; publishes the default settings. The backup
  /// state outside the database is kept. Call it through `LocalReset`, which
  /// pauses the automatic backup first.
  Future<void> wipeLocalData() async {
    await _cancelReminders();
    await _db.transaction(() async {
      await _db.customStatement('PRAGMA defer_foreign_keys = ON');
      await deleteAllRows(_db);
      await _db.seedFreshInstall();
    });
    // The rows are gone: from here on, best effort.
    await _quietly(_janitor.store.deleteAll);
    await _janitor.sweep();
    final build = Directory('${(await _tempDir()).path}/$backupBuildDir');
    final safety = (await _snapshotFile()).parent;
    for (final dir in [build, safety]) {
      await _quietly(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
    }
    await _publishSettings(const AppSettings());
  }

  Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } on FileSystemException catch (e) {
      debugPrint('Local reset: $e');
    }
  }

  /// When the safety copy was made, or null when there is nothing to undo.
  Future<DateTime?> snapshotDate() async {
    final file = await _snapshotFile();
    return file.existsSync() ? file.lastModifiedSync() : null;
  }

  /// Swaps the data with the safety copy: the current data becomes the new
  /// safety copy, so the undo can itself be undone. Returns true when the
  /// undone import was a restore from the backup location (the marker stays,
  /// so undoing this undo says so too): the caller holds the automatic backup.
  /// Throws [ImportException] (`failed`) when there is nothing to undo.
  Future<bool> undoLastImport() async {
    final file = await _snapshotFile();
    if (!file.existsSync()) throw const ImportException(ImportProblem.failed);
    final restore = (await _restoreMarker()).existsSync();
    await applyImport(
      await readImport(file),
      ImportMode.replace,
      restore: restore,
    );
    return restore;
  }
}

Future<void> _zipInIsolate(
  String jsonPath,
  String zipPath,
  int stampMs,
  List<(String name, String path)> photos,
) => Isolate.run(() async {
  final stamp = DateTime.fromMillisecondsSinceEpoch(stampMs);
  final zip = await ZipWriter.create(File(zipPath), now: () => stamp);
  await zip.addFile(dataJsonEntry, File(jsonPath));
  for (final (name, path) in photos) {
    await zip.addFile(name, File(path), deflate: false);
  }
  await zip.close();
});
