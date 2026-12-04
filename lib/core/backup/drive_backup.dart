import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../platform/file_transfer.dart';
import '../platform/google_auth.dart';
import 'drive_ref.dart';

export 'drive_ref.dart';

part 'drive_session.dart';

/// What a listed backup is.
enum DriveVersionKind {
  /// The file the backup writes now.
  current,

  /// An older revision Drive keeps of it.
  revision,

  /// The copy saved before the backup was replaced (ADR-0053).
  previous,
}

/// One backup on Drive the user can restore.
class DriveBackupVersion {
  /// Creates a version.
  const DriveBackupVersion({
    required this.fileId,
    required this.kind,
    required this.modifiedTime,
    this.revisionId,
    this.size,
    this.keepForever = false,
  });

  /// The Drive file the bytes belong to.
  final String fileId;

  /// What it is.
  final DriveVersionKind kind;

  /// When it was saved (UTC, from Drive).
  final DateTime modifiedTime;

  /// The revision id; null for [DriveVersionKind.current] and `previous`.
  final String? revisionId;

  /// Bytes; null when Drive does not say.
  final int? size;

  /// Whether the revision is already pinned (an unpin must not undo that).
  final bool keepForever;
}

/// A Drive read or copy failed; [status] uses the write mapping.
class DriveFailure implements Exception {
  /// Creates the failure.
  const DriveFailure(this.status);

  /// Offline, unavailable, storageFull or failed.
  final BackupWriteStatus status;

  @override
  String toString() => 'DriveFailure($status)';
}

/// The result of [DriveBackup.choose]: the location (with the file id when a
/// backup was found) and that file.
typedef DriveChoice = ({BackupLocation location, DriveBackupVersion? existing});

/// Google Drive as a backup location through Drive REST v3 (ADR-0037): the
/// only place in the app that opens network connections.
class DriveBackup {
  /// Creates the client; the bases are injectable for tests.
  DriveBackup({
    required this._auth,
    Uri? apiBase,
    Uri? uploadBase,
    this.timeout = const Duration(seconds: 30),
    this.minUploadTime = const Duration(minutes: 5),
    this.uploadBytesPerSecond = 32 * 1024,
  }) : _api = apiBase ?? Uri.parse('https://www.googleapis.com/drive/v3'),
       _up =
           uploadBase ??
           Uri.parse('https://www.googleapis.com/upload/drive/v3');

  final GoogleAuth _auth;
  final Uri _api;
  final Uri _up;

  /// The limit for connecting and for each response (not the upload body).
  final Duration timeout;

  /// The upload body's limit is the larger of this and the size at
  /// [uploadBytesPerSecond]: backups with photos can be tens of MB.
  final Duration minUploadTime;

  /// The slowest upload rate still waited for.
  final int uploadBytesPerSecond;

  /// The limit of a body of [length] bytes (either direction); unknown sizes
  /// get the minimum.
  Duration _transferLimit(int? length) {
    if (length == null) return minUploadTime;
    final bySize = Duration(
      microseconds:
          length * Duration.microsecondsPerSecond ~/ uploadBytesPerSecond,
    );
    return bySize > minUploadTime ? bySize : minUploadTime;
  }

  static const String _folderMime = 'application/vnd.google-apps.folder';
  static const String _zipMime = 'application/zip';

  /// Whether [at] is a Drive location.
  static bool owns(BackupLocation? at) =>
      at?.ref.startsWith('gdrive:') ?? false;

  /// Whether Drive can be offered on this device.
  Future<bool> isAvailable() => _auth.isAvailable();

  /// Asks for access, then finds or creates the [folderName] folder and looks
  /// for [fileName] in it. Null when the user cancels; throws
  /// [GoogleAuthException] otherwise.
  Future<DriveChoice?> choose({
    required String folderName,
    required String fileName,
  }) async {
    final grant = await _auth.driveToken(interactive: true);
    if (grant == null) return null;
    try {
      return await _session(grant.token, (s) async {
        // The account Play services authorized is the one asked for later;
        // Drive's own answer is only a fallback.
        final email = grant.account ?? await _aboutEmail(s);
        final folder = await s.folder(folderName);
        final found = await s.find(
          _Session.inFolder(fileName, folder),
          fields: _versionFields,
        );
        final existing = found == null
            ? null
            : _version(found, DriveVersionKind.current);
        return (
          location: BackupLocation(
            ref: DriveRef(
              account: email,
              folderId: folder,
              fileId: existing?.fileId,
            ).ref,
            label: 'Google Drive · $email › $folderName',
          ),
          existing: existing,
        );
      });
    } on Exception catch (e) {
      throw GoogleAuthException(
        _status(e) == BackupWriteStatus.offline
            ? GoogleAuthFailure.offline
            : GoogleAuthFailure.failed,
      );
    }
  }

  Future<String> _aboutEmail(_Session s) async {
    final about = await s.send(
      'GET',
      _at(_api, 'about', {'fields': 'user(emailAddress)'}),
    );
    final email = (about['user'] as Map?)?['emailAddress'];
    if (email is! String) throw const FormatException('No email');
    return email;
  }

  /// Uploads [file] as [fileName] into the folder of [at] (recreated as
  /// [folderName] when gone); `refreshed` is set when an id changed. A
  /// same-named file [at] did not know is left alone: `exists`, with the ref
  /// that points at it.
  Future<({BackupWriteStatus status, BackupLocation? refreshed})> write(
    BackupLocation at,
    File file, {
    required String folderName,
    required String fileName,
  }) async {
    try {
      final next = await _withToken(
        at,
        (s, ref) =>
            s.put(ref, file, folderName: folderName, fileName: fileName),
      );
      final changed = next.ref.ref != at.ref;
      return (
        status: next.exists ? BackupWriteStatus.exists : BackupWriteStatus.ok,
        refreshed: changed
            ? BackupLocation(ref: next.ref.ref, label: at.label)
            : null,
      );
    } on Exception catch (e) {
      return (status: _status(e), refreshed: null);
    }
  }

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
        _at(_api, 'files/$id/revisions', {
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
        final uri = _at(_api, path, {'alt': 'media'});
        try {
          await s.fetch(uri, to, size: v.size);
        } on DriveHttpException catch (e) {
          if (e.status != 403 || !isRevision || v.keepForever) rethrow;
          await s.pin(v.fileId, v.revisionId!, on: true);
          try {
            await s.fetch(uri, to, size: v.size);
          } finally {
            await _quiet(s.pin(v.fileId, v.revisionId!, on: false));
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

  /// Revokes the app's Drive access for the account of [at]; best effort.
  Future<void> release(BackupLocation at) async {
    final ref = DriveRef.parse(at.ref);
    if (ref != null) await _quiet(_auth.revoke(ref.account));
  }

  static BackupWriteStatus _status(Exception e) => switch (e) {
    // A TLS handshake failure is not a missing network (captive portal,
    // proxy, clock): retried, but shown as failed.
    HandshakeException() => BackupWriteStatus.failed,
    SocketException() ||
    HttpException() ||
    TimeoutException() => BackupWriteStatus.offline,
    GoogleAuthException(failure: GoogleAuthFailure.offline) =>
      BackupWriteStatus.offline,
    GoogleAuthException(failure: GoogleAuthFailure.failed) =>
      BackupWriteStatus.failed,
    GoogleAuthException() => BackupWriteStatus.unavailable,
    DriveHttpException(status: 403, :final reasons)
        when reasons.contains('storageQuotaExceeded') =>
      BackupWriteStatus.storageFull,
    DriveHttpException(status: 403, :final reasons)
        when reasons.contains('insufficientPermissions') ||
            reasons.contains('appNotAuthorizedToFile') =>
      BackupWriteStatus.unavailable,
    _ => BackupWriteStatus.failed,
  };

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

  /// Runs [run] with the account's silent token and the parsed ref; a 401
  /// clears the token and retries once with a fresh one.
  Future<T> _withToken<T>(
    BackupLocation at,
    Future<T> Function(_Session, DriveRef) run,
  ) async {
    // A grant that is gone, a bad ref and a second 401 all mean "no access".
    const noAccess = GoogleAuthException(GoogleAuthFailure.needsUser);
    final ref = DriveRef.parse(at.ref);
    if (ref == null) throw noAccess;
    String? rejected;
    for (var attempt = 0; ; attempt++) {
      final token = (await _auth.driveToken(
        interactive: false,
        account: ref.account,
      ))?.token;
      if (token == null) throw noAccess;
      // The same token again would only be rejected again.
      if (token == rejected) {
        throw const GoogleAuthException(GoogleAuthFailure.failed);
      }
      try {
        return await _session(token, (s) => run(s, ref));
      } on DriveHttpException catch (e) {
        if (e.status != 401) rethrow;
        await _quiet(_auth.clearToken(token));
        rejected = token;
        // One retry with a fresh token.
        if (attempt > 0) throw noAccess;
      }
    }
  }

  /// [_withToken] for reads and copies: every failure is a [DriveFailure].
  Future<T> _read<T>(
    BackupLocation at,
    Future<T> Function(_Session, DriveRef) run,
  ) async {
    try {
      return await _withToken(at, run);
    } on Exception catch (e) {
      throw DriveFailure(_status(e));
    }
  }

  Future<T> _session<T>(String token, Future<T> Function(_Session) run) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      return await run(_Session(this, client, token));
    } finally {
      client.close(force: true);
    }
  }

  static Uri _at(Uri base, String path, [Map<String, String>? query]) =>
      base.replace(path: '${base.path}/$path', queryParameters: query);

  static Future<void> _quiet(Future<void> action) async {
    try {
      await action;
    } on Exception {
      // Best effort.
    }
  }
}
