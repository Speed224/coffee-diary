part of 'drive_backup.dart';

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

/// The upload body did not finish within its size-based limit.
class DriveUploadTimeout implements Exception {
  /// Creates the exception.
  const DriveUploadTimeout();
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
      final length = await file.length();
      wait = d._uploadLimit(length);
      req.headers.contentType = ContentType.parse(DriveBackup._zipMime);
      req.contentLength = length;
    }
    final HttpClientResponse res;
    final String text;
    try {
      if (file != null) await req.addStream(file.openRead()).timeout(wait);
      res = await req.close().timeout(wait);
      text = await res.transform(utf8.decoder).join().timeout(wait);
    } on TimeoutException {
      // A stalled upload body is not "offline": it would wait forever.
      if (file != null) throw const DriveUploadTimeout();
      rethrow;
    }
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
