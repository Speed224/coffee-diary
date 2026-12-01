import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../platform/file_transfer.dart';
import '../platform/google_auth.dart';
import 'drive_ref.dart';

export 'drive_ref.dart';

/// Google Drive as a backup location through Drive REST v3 (ADR-0037): the
/// only place in the app that opens network connections.
class DriveBackup {
  /// Creates the client; the bases are injectable for tests.
  DriveBackup({
    required this._auth,
    Uri? apiBase,
    Uri? uploadBase,
    this.timeout = const Duration(seconds: 30),
  }) : _api = apiBase ?? Uri.parse('https://www.googleapis.com/drive/v3'),
       _up =
           uploadBase ??
           Uri.parse('https://www.googleapis.com/upload/drive/v3');

  final GoogleAuth _auth;
  final Uri _api;
  final Uri _up;

  /// The limit for connecting and for each response (not the upload body).
  final Duration timeout;

  static const Duration _uploadTimeout = Duration(minutes: 5);
  static const String _folderMime = 'application/vnd.google-apps.folder';
  static const String _zipMime = 'application/zip';

  /// Whether [at] is a Drive location.
  static bool owns(BackupLocation? at) =>
      at?.ref.startsWith('gdrive:') ?? false;

  /// Whether Drive can be offered on this device.
  Future<bool> isAvailable() => _auth.isAvailable();

  /// Asks for access, then finds or creates the [folderName] folder. Null
  /// when the user cancels; throws [GoogleAuthException] otherwise.
  Future<BackupLocation?> choose({
    required String folderName,
    required String fileName,
  }) async {
    final token = await _auth.driveToken(interactive: true);
    if (token == null) return null;
    try {
      return await _session(token, (s) async {
        final about = await s.send(
          'GET',
          _at(_api, 'about', {'fields': 'user(emailAddress)'}),
        );
        final email = (about['user'] as Map?)?['emailAddress'];
        if (email is! String) throw const FormatException('No email');
        final folder = await s.folder(folderName);
        return BackupLocation(
          ref: DriveRef(account: email, folderId: folder).ref,
          label: 'Google Drive · $email › $folderName',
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

  /// Uploads [file] as [fileName] into the folder of [at] (recreated as
  /// [folderName] when gone); `refreshed` is set when an id changed.
  Future<({BackupWriteStatus status, BackupLocation? refreshed})> write(
    BackupLocation at,
    File file, {
    required String folderName,
    required String fileName,
  }) async {
    // A grant that is gone, a bad ref and a second 401 all mean "no access".
    const noAccess = GoogleAuthException(GoogleAuthFailure.needsUser);
    try {
      final ref = DriveRef.parse(at.ref);
      if (ref == null) throw noAccess;
      for (var attempt = 0; ; attempt++) {
        final token = await _auth.driveToken(
          interactive: false,
          account: ref.account,
        );
        if (token == null) throw noAccess;
        try {
          final next = await _session(
            token,
            (s) => s.put(ref, file, folderName: folderName, fileName: fileName),
          );
          final changed = next.ref != ref.ref;
          return (
            status: BackupWriteStatus.ok,
            refreshed: changed
                ? BackupLocation(ref: next.ref, label: at.label)
                : null,
          );
        } on DriveHttpException catch (e) {
          if (e.status != 401) rethrow;
          await _quiet(_auth.clearToken(token));
          // One retry with a fresh token.
          if (attempt > 0) throw noAccess;
        }
      }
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
    SocketException() ||
    HandshakeException() ||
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

/// The Drive API answered with an error status.
class DriveHttpException implements Exception {
  /// Creates the exception.
  const DriveHttpException(this.status, this.reasons);

  /// The HTTP status.
  final int status;

  /// The `error.errors[].reason` values.
  final List<String> reasons;

  @override
  String toString() => 'DriveHttpException($status, $reasons)';
}

/// One operation's requests, sharing a client and a token.
class _Session {
  _Session(this.d, this.client, this.token);

  final DriveBackup d;
  final HttpClient client;
  final String token;

  /// Sends a request; the decoded JSON body, or [DriveHttpException].
  Future<Map<String, Object?>> send(
    String method,
    Uri uri, {
    Object? json,
    Map<String, String> headers = const {},
    File? file,
    void Function(HttpHeaders)? onHeaders,
  }) async {
    final req = await client.openUrl(method, uri).timeout(d.timeout);
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    headers.forEach(req.headers.set);
    var wait = d.timeout;
    if (json != null) {
      final bytes = utf8.encode(jsonEncode(json));
      req.headers.contentType = ContentType.json;
      req.contentLength = bytes.length;
      req.add(bytes);
    } else if (file != null) {
      wait = DriveBackup._uploadTimeout;
      req.headers.contentType = ContentType.parse(DriveBackup._zipMime);
      req.contentLength = await file.length();
      await req.addStream(file.openRead()).timeout(wait);
    }
    final res = await req.close().timeout(wait);
    final text = await res.transform(utf8.decoder).join().timeout(wait);
    onHeaders?.call(res.headers);
    final error = res.statusCode >= 400;
    Object? body;
    try {
      body = text.isEmpty ? null : jsonDecode(text);
    } on FormatException {
      if (!error) rethrow;
    }
    if (error) {
      final err = body is Map ? body['error'] : null;
      final errors = err is Map ? err['errors'] : null;
      throw DriveHttpException(res.statusCode, [
        if (errors is List)
          for (final e in errors)
            if (e is Map && e['reason'] is String) e['reason'] as String,
      ]);
    }
    return body is Map<String, Object?> ? body : const {};
  }

  /// Whether [id] exists and is not in the trash.
  Future<bool> alive(String id) async {
    try {
      final f = await send(
        'GET',
        DriveBackup._at(d._api, 'files/$id', {'fields': 'id,trashed'}),
      );
      return f['trashed'] != true;
    } on DriveHttpException catch (e) {
      if (e.status == 404) return false;
      rethrow;
    }
  }

  /// The id of the first match of [q], or null.
  Future<String?> find(String q, {bool spaces = false}) async {
    final r = await send(
      'GET',
      DriveBackup._at(d._api, 'files', {
        'q': q,
        'orderBy': 'createdTime',
        'pageSize': '1',
        'fields': 'files(id)',
        if (spaces) 'spaces': 'drive',
      }),
    );
    final files = r['files'];
    if (files is! List) throw const FormatException('No files');
    final id = files.isEmpty ? null : (files.first as Map?)?['id'];
    return id is String ? id : null;
  }

  /// The app's [name] folder in My Drive, created when missing.
  Future<String> folder(String name) async {
    final found = await find(
      "name = '${_quote(name)}' and mimeType = '${DriveBackup._folderMime}' "
      'and trashed = false',
      spaces: true,
    );
    if (found != null) return found;
    final r = await send(
      'POST',
      DriveBackup._at(d._api, 'files', {'fields': 'id'}),
      json: {'name': name, 'mimeType': DriveBackup._folderMime},
    );
    return _id(r);
  }

  /// Uploads [file]; the ref with the ids actually used.
  Future<DriveRef> put(
    DriveRef ref,
    File file, {
    required String folderName,
    required String fileName,
  }) async {
    final cached = ref.fileId;
    if (cached != null && await alive(cached)) {
      await upload('PATCH', 'files/$cached', const {}, file);
      return ref;
    }
    var folder = ref.folderId;
    if (!await alive(folder)) folder = await this.folder(folderName);
    final found = await find(
      "name = '${_quote(fileName)}' and '${_quote(folder)}' in parents "
      'and trashed = false',
    );
    final id = found != null
        ? await upload('PATCH', 'files/$found', const {}, file)
        : await upload('POST', 'files', {
            'name': fileName,
            'parents': [folder],
            'mimeType': DriveBackup._zipMime,
          }, file);
    return DriveRef(account: ref.account, folderId: folder, fileId: id);
  }

  /// A resumable upload: start the session, then send the bytes once.
  Future<String> upload(
    String method,
    String path,
    Map<String, Object?> meta,
    File file,
  ) async {
    String? location;
    await send(
      method,
      DriveBackup._at(d._up, path, {'uploadType': 'resumable', 'fields': 'id'}),
      json: meta,
      headers: {
        'X-Upload-Content-Type': DriveBackup._zipMime,
        'X-Upload-Content-Length': '${await file.length()}',
      },
      onHeaders: (h) => location = h.value(HttpHeaders.locationHeader),
    );
    final session = location == null ? null : Uri.tryParse(location!);
    // The token only goes back to the upload host.
    if (session == null ||
        session.scheme != d._up.scheme ||
        session.authority != d._up.authority) {
      throw const FormatException('Bad upload session');
    }
    return _id(await send('PUT', session, file: file));
  }

  static String _id(Map<String, Object?> r) => switch (r['id']) {
    final String id => id,
    _ => throw const FormatException('No id'),
  };

  static String _quote(String s) =>
      s.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
}
