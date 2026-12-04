part of 'drive_backup.dart';

/// The restore side of [DriveBackup] (a mixin so tests can still override it): listing versions, downloading one and
/// keeping the previous copy (ADR-0053).
mixin _DriveVersions {
  Uri get _api;

  Future<T> _read<T>(
    BackupLocation at,
    Future<T> Function(_Session, DriveRef) run,
  );

  /// The backups of [at] on Drive, newest first: the current file, its older
  /// revisions and the [previousName] copy. Throws [DriveFailure].
  Future<List<DriveBackupVersion>> versions(
    BackupLocation at, {
    required String fileName,
    required String previousName,
  }) => _read(at, (s, ref) async {
    final out = <DriveBackupVersion>[];
    final head = await s.resolve(ref, fileName, fields: _versionFields);
    final id = head?['id'];
    if (head != null && id is String) {
      out.add(_version(head, DriveVersionKind.current));
      final r = await s.send(
        'GET',
        DriveBackup._at(_api, 'files/$id/revisions', {
          'pageSize': '1000',
          'fields': 'revisions(id,modifiedTime,size,keepForever)',
        }),
      );
      final revisions = r['revisions'];
      if (revisions is List) {
        for (final rev in revisions) {
          if (rev is! Map<String, Object?> ||
              rev['id'] == head['headRevisionId']) {
            continue;
          }
          out.add(_version(rev, DriveVersionKind.revision, fileId: id));
        }
      }
    }
    final copies = await s.list(
      _Session.inFolder(previousName, ref.folderId),
      fields: _versionFields,
    );
    if (copies.isNotEmpty) {
      final previous = [
        for (final c in copies) _version(c, DriveVersionKind.previous),
      ]..sort((a, b) => b.modifiedTime.compareTo(a.modifiedTime));
      out.add(previous.first);
    }
    return out..sort((a, b) => b.modifiedTime.compareTo(a.modifiedTime));
  });

  /// Downloads [v] to [to]. An older revision Drive refuses (403) is pinned
  /// (Keep Forever) for the download and unpinned afterwards, only when this
  /// call pinned it. Throws [DriveFailure]; no partial file is left.
  Future<void> download(BackupLocation at, DriveBackupVersion v, File to) =>
      _read(at, (s, _) async {
        final isRevision = v.kind == DriveVersionKind.revision;
        final path = isRevision
            ? 'files/${v.fileId}/revisions/${v.revisionId}'
            : 'files/${v.fileId}';
        final uri = DriveBackup._at(_api, path, {'alt': 'media'});
        try {
          await s.fetch(uri, to, size: v.size);
        } on DriveHttpException catch (e) {
          if (e.status != 403 || !isRevision || v.keepForever) rethrow;
          await s.pin(v.fileId, v.revisionId!, on: true);
          try {
            await s.fetch(uri, to, size: v.size);
          } finally {
            await DriveBackup._quiet(s.pin(v.fileId, v.revisionId!, on: false));
          }
        }
      });

  /// Saves a server-side copy of the backup as [previousName] in the folder,
  /// then deletes older copies with that name (never zero copies). Nothing to
  /// do when there is no backup yet. Throws [DriveFailure].
  Future<void> keepPrevious(
    BackupLocation at, {
    required String fileName,
    required String previousName,
  }) => _read(at, (s, ref) async {
    final src = await s.resolve(ref, fileName, fields: 'id,modifiedTime');
    final id = src?['id'];
    if (src == null || id is! String) return;
    final copy = await s.copy(
      id,
      previousName,
      ref.folderId,
      src['modifiedTime'],
    );
    try {
      for (final old in await s.list(
        _Session.inFolder(previousName, ref.folderId),
      )) {
        final oldId = old['id'];
        if (oldId is String && oldId != copy) await s.delete(oldId);
      }
    } on Exception {
      // Best effort: the next replace cleans up.
    }
  });

  static const String _versionFields = 'id,modifiedTime,size,headRevisionId';

  static DriveBackupVersion _version(
    Map<String, Object?> m,
    DriveVersionKind kind, {
    String? fileId,
  }) {
    final id = m['id'];
    final time = m['modifiedTime'];
    if (id is! String || time is! String) {
      throw const FormatException('Bad version');
    }
    return DriveBackupVersion(
      fileId: fileId ?? id,
      kind: kind,
      modifiedTime: DateTime.parse(time).toUtc(),
      revisionId: kind == DriveVersionKind.revision ? id : null,
      size: switch (m['size']) {
        final String n => int.tryParse(n),
        final int n => n,
        _ => null,
      },
      keepForever: m['keepForever'] == true,
    );
  }
}
