import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../platform/file_transfer.dart';
import '../platform/google_auth.dart';
import 'drive_ref.dart';

export 'drive_ref.dart';

part 'drive_session.dart';
part 'drive_versions.dart';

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
class DriveBackupVersion implements FoundBackup {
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
  @override
  final DateTime modifiedTime;

  /// The revision id; null for [DriveVersionKind.current] and `previous`.
  final String? revisionId;

  /// Bytes; null when Drive does not say.
  @override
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
class DriveBackup with _DriveVersions {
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
  @override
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
          fields: _DriveVersions._versionFields,
        );
        final existing = found == null
            ? null
            : _DriveVersions._version(found, DriveVersionKind.current);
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
  @override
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
