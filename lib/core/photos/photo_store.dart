import 'dart:io';

import '../utils/ids.dart';

/// Photo files under `<documents>/photos/`, addressed by relative paths such
/// as `photos/<uuid>.jpg` (ADR-0022). A file is written once and never
/// overwritten; the database stores only the relative path.
class PhotoStore {
  /// Creates a store on the app documents directory [documents].
  PhotoStore(Directory documents) : _documents = documents.path;

  final String _documents;
  final Set<String> _pinned = {};

  /// The only accepted photo path shape (same as the backup ZIP whitelist).
  static final RegExp pathPattern = RegExp(
    r'^photos/[A-Za-z0-9_-]{1,64}\.(jpg|jpeg|png)$',
  );

  /// Name of the staging folders an import extracts photos into.
  static const String stagingPrefix = '.staging-';

  /// The `photos/` directory (may not exist yet).
  Directory get dir => Directory('$_documents/photos');

  /// The file of [relPath]; throws [ArgumentError] unless it matches
  /// [pathPattern] (so `../x` or nested paths never reach the file system).
  File fileOf(String relPath) {
    if (!pathPattern.hasMatch(relPath)) {
      throw ArgumentError.value(relPath, 'relPath', 'not a photo path');
    }
    return File('$_documents/$relPath');
  }

  /// A new unused path `photos/<uuid>.jpg`; the file is not created, the path
  /// is pinned until [unpin] (a photo of a form that is not saved yet must
  /// survive a cleanup).
  String newPath() {
    dir.createSync(recursive: true);
    final path = 'photos/${newId()}.jpg';
    _pinned.add(path);
    return path;
  }

  /// Marks [relPath] as safe to clean up when nothing references it.
  void unpin(String relPath) => _pinned.remove(relPath);

  /// Whether [relPath] is pinned.
  bool isPinned(String relPath) => _pinned.contains(relPath);

  /// A snapshot of the pinned paths.
  Set<String> get pinned => {..._pinned};

  /// Whether the file of [relPath] exists; false for null or a bad path.
  Future<bool> exists(String? relPath) async =>
      relPath != null &&
      pathPattern.hasMatch(relPath) &&
      await fileOf(relPath).exists();

  /// Deletes the whole `photos/` directory and forgets the pins (local reset,
  /// ADR-0041); a missing directory is fine.
  Future<void> deleteAll() async {
    _pinned.clear();
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// Deletes the file of [relPath] (a missing file is fine) and unpins it.
  Future<void> delete(String relPath) async {
    final file = fileOf(relPath);
    _pinned.remove(relPath);
    if (await file.exists()) await file.delete();
  }
}
