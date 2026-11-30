import 'dart:io';

import 'package:flutter/foundation.dart';

import '../db/app_database.dart';
import '../export/export_tables.dart';
import 'photo_store.dart';

/// Deletes photo files no row references (ADR-0022). Which columns hold
/// photos comes from [photoColumns]; nothing here names a table or column.
class PhotoJanitor {
  /// Creates a janitor; [captures] is the temporary folder of raw camera
  /// captures, emptied by [sweep].
  PhotoJanitor(this._db, this.store, {this.captures});

  final AppDatabase _db;

  /// The files this janitor cleans.
  final PhotoStore store;

  /// Raw captures folder (`<temp>/captures`), if any.
  final Directory? captures;

  static final RegExp _fileName = RegExp(
    r'^[A-Za-z0-9_-]{1,64}\.(jpg|jpeg|png)$',
  );

  /// Every photo path some row references (one query per photo column).
  Future<Set<String>> referenced() async {
    final paths = <String>{};
    for (final photo in photoColumns) {
      final column = photo.column(_db);
      final query = _db.selectOnly(photo.table.table(_db), distinct: true)
        ..addColumns([column])
        ..where(column.isNotNull());
      for (final row in await query.get()) {
        paths.add(row.read(column)!);
      }
    }
    return paths;
  }

  /// Call after a commit: deletes [relPath] when no row references it and it
  /// is not pinned. Best effort: errors are logged and ignored.
  Future<void> release(String? relPath) async {
    if (relPath == null || !PhotoStore.pathPattern.hasMatch(relPath)) return;
    try {
      if (store.isPinned(relPath)) return;
      if ((await referenced()).contains(relPath)) return;
      await store.delete(relPath);
    } on Exception catch (e) {
      debugPrint('Photo release failed: $e');
    }
  }

  /// Deletes unreferenced, unpinned photo files, import staging folders and
  /// the captures folder content; returns how many photo files went. Only
  /// names of the photo shape are touched and links are never followed. Best
  /// effort: errors are logged and ignored.
  Future<int> sweep() async {
    var deleted = 0;
    try {
      final files = <String, File>{};
      final stagings = <Directory>[];
      final dir = store.dir;
      if (await dir.exists()) {
        await for (final e in dir.list(followLinks: false)) {
          final name = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
          if (e is File && _fileName.hasMatch(name)) {
            files['photos/$name'] = e;
          } else if (e is Directory &&
              name.startsWith(PhotoStore.stagingPrefix)) {
            stagings.add(e);
          }
        }
      }
      // Order matters: files listed, then pins, then references. A listed
      // file was pinned when created; if it is no longer pinned its save has
      // committed and the query below sees it.
      final pinned = store.pinned;
      final referenced = await this.referenced();
      for (final entry in files.entries) {
        if (pinned.contains(entry.key) || referenced.contains(entry.key)) {
          continue;
        }
        try {
          await entry.value.delete();
          deleted++;
        } on FileSystemException catch (e) {
          debugPrint('Photo sweep failed for ${entry.key}: $e');
        }
      }
      for (final s in stagings) {
        await _deleteTree(s);
      }
      final temp = captures;
      if (temp != null && await temp.exists()) {
        await for (final e in temp.list(followLinks: false)) {
          await _deleteTree(e);
        }
      }
    } on Exception catch (e) {
      debugPrint('Photo sweep failed: $e');
    }
    return deleted;
  }

  Future<void> _deleteTree(FileSystemEntity e) async {
    try {
      await e.delete(recursive: true);
    } on FileSystemException catch (err) {
      debugPrint('Photo sweep failed for ${e.path}: $err');
    }
  }
}
