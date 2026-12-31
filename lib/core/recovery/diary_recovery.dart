import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../backup/backup_state.dart';
import '../db/app_database.dart';
import '../export/import_reader.dart';
import '../export/importer.dart';
import '../photos/photo_janitor.dart';
import '../photos/photo_store.dart';
import '../settings/app_settings.dart';
import '../settings/settings_repository.dart';
import 'set_aside.dart';

/// An open database and the settings read from it: reading them also creates
/// or upgrades the file, so having one means the diary works.
typedef OpenedDiary = ({AppDatabase db, AppSettings settings});

/// Opens the diary at launch, and gets the app out of a diary that does not
/// open (ADR-0064): a new empty one or a backup takes its place, and its
/// files are set aside, never deleted. Every way out is all or nothing: when
/// it fails or the app is killed, the files are where they were.
class DiaryRecovery {
  /// Creates it. [documents] and [support] come from `path_provider`; [open]
  /// opens the database in [documents] (tests open a plain file).
  DiaryRecovery({
    required this.documents,
    required this.support,
    this._open = AppDatabase.open,
    BackupStateStore? backupState,
    DateTime Function()? now,
  }) : _backupState = backupState ?? FileBackupStateStore(() async => support),
       _now = now ?? DateTime.now;

  /// Holds the database and the photos.
  final Directory documents;

  /// Holds the diaries set aside.
  final Directory support;

  final AppDatabase Function() _open;
  final BackupStateStore _backupState;
  final DateTime Function() _now;

  /// Opens the diary, first undoing a way out that was interrupted. Throws
  /// whatever kept it from opening.
  Future<OpenedDiary> open() async {
    await _undoInterrupted();
    return _openWith((_) async {});
  }

  /// Sets the current diary aside and opens an empty one.
  Future<OpenedDiary> startOver() => _replace((_) async {});

  /// Sets the current diary aside and opens the one in [backup]. Throws
  /// `ImportException` when the file is not a usable backup.
  Future<OpenedDiary> restore(File backup) => _replace((db) async {
    final plan = await ImportReader(db).read(backup);
    // No reminder is known before the app runs, so there is none to cancel.
    await Importer(
      db,
      cancelReminders: () async {},
      janitor: PhotoJanitor(db, PhotoStore(documents)),
    ).apply(plan, ImportMode.replace);
  });

  /// Zips the files of the current diary as they are into [target], once an
  /// interrupted way out is undone (else some would be in the other folder).
  Future<File> pack(File target) async {
    await _undoInterrupted();
    return packDiary(documents, target);
  }

  Future<OpenedDiary> _openWith(Future<void> Function(AppDatabase) fill) async {
    final db = _open();
    try {
      final settings = SettingsRepository(db);
      await settings.load();
      await fill(db);
      return (db: db, settings: await settings.load());
    } on Object {
      await _closeQuietly(db);
      rethrow;
    }
  }

  Future<OpenedDiary> _replace(Future<void> Function(AppDatabase) fill) async {
    await _undoInterrupted();
    final root = '${support.path}/$setAsideFolder';
    final aside = Directory('$root/${_now().millisecondsSinceEpoch}');
    await aside.create(recursive: true);
    OpenedDiary? opened;
    try {
      final present = [
        for (final n in diaryFileNames)
          if (existsAt('${documents.path}/$n')) n,
      ];
      final marker = File('${aside.path}/$movingMarker');
      final part = File('${marker.path}.part');
      await part.writeAsString(jsonEncode(present), flush: true);
      await part.rename(marker.path);
      for (final name in present) {
        await _move(name, from: documents, to: aside);
      }
      opened = await _openWith(fill);
      // The automatic backup must not replace the last good file with this
      // diary; the user resumes it, as after a local reset (ADR-0041).
      final backup = await _backupState.load();
      await _backupState.save(backup.copyWith(paused: true));
      await marker.delete();
      return opened;
    } on Object {
      final db = opened?.db;
      if (db != null) await _closeQuietly(db);
      await _undo(aside);
      rethrow;
    }
  }

  Future<void> _undoInterrupted() async {
    final root = Directory('${support.path}/$setAsideFolder');
    if (!root.existsSync()) return;
    for (final dir in root.listSync().whereType<Directory>()) {
      if (File('${dir.path}/$movingMarker').existsSync()) await _undo(dir);
    }
  }

  /// Puts the files of [aside] back. The marker lists the files the diary
  /// had: one that is not in [aside] never moved (or is back already) and
  /// stays; any other file belongs to the new diary and goes. Safe to repeat.
  Future<void> _undo(Directory aside) async {
    final marker = File('${aside.path}/$movingMarker');
    if (marker.existsSync()) {
      final had = await _filesIn(marker);
      for (final name in diaryFileNames) {
        final moved = existsAt('${aside.path}/$name');
        if (moved || !had.contains(name)) {
          await _deleteAt('${documents.path}/$name');
        }
        if (moved) await _move(name, from: aside, to: documents);
      }
    }
    await aside.delete(recursive: true);
  }

  /// The files listed in [marker]. An unreadable one counts as listing all of
  /// them: then nothing is deleted that is not put back.
  Future<Set<Object?>> _filesIn(File marker) async {
    try {
      final json = jsonDecode(await marker.readAsString());
      if (json is List) return json.toSet();
    } on Exception catch (e) {
      debugPrint('Unreadable $movingMarker: $e');
    }
    return diaryFileNames.toSet();
  }

  Future<void> _move(
    String name, {
    required Directory from,
    required Directory to,
  }) async {
    final path = '${from.path}/$name';
    final entity = FileSystemEntity.isDirectorySync(path)
        ? Directory(path)
        : File(path);
    await entity.rename('${to.path}/$name');
  }

  Future<void> _deleteAt(String path) async {
    if (FileSystemEntity.isDirectorySync(path)) {
      await Directory(path).delete(recursive: true);
    } else if (existsAt(path)) {
      await File(path).delete();
    }
  }

  Future<void> _closeQuietly(AppDatabase db) async {
    try {
      await db.close();
    } on Object catch (e) {
      debugPrint('Closing a failed diary: $e');
    }
  }
}
