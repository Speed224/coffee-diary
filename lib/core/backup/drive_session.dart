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
      wait = d._transferLimit(length);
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
    if (error) throw _error(res.statusCode, body);
    return body is Map<String, Object?> ? body : const {};
  }

  static DriveHttpException _error(int status, Object? body) {
    final err = body is Map ? body['error'] : null;
    final errors = err is Map ? err['errors'] : null;
    return DriveHttpException(status, [
      if (errors is List)
        for (final e in errors)
          if (e is Map && e['reason'] is String) e['reason'] as String,
    ]);
  }

  /// The [fields] of file [id]; null when it is gone or in the trash.
  Future<Map<String, Object?>?> meta(
    String id, {
    String fields = 'id,trashed',
  }) async {
    try {
      final f = await send(
        'GET',
        DriveBackup._at(d._api, 'files/$id', {
          'fields': fields.contains('trashed') ? fields : '$fields,trashed',
        }),
      );
      return f['trashed'] == true ? null : f;
    } on DriveHttpException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  /// Whether [id] exists and is not in the trash.
  Future<bool> alive(String id) async => await meta(id) != null;

  /// Every match of [q] (oldest first), each with the [fields] asked for.
  Future<List<Map<String, Object?>>> list(
    String q, {
    String fields = 'id',
    bool spaces = false,
    int pageSize = 100,
  }) async {
    final r = await send(
      'GET',
      DriveBackup._at(d._api, 'files', {
        'q': q,
        'orderBy': 'createdTime',
        'pageSize': '$pageSize',
        'fields': 'files($fields)',
        if (spaces) 'spaces': 'drive',
      }),
    );
    final files = r['files'];
    if (files is! List) throw const FormatException('No files');
    return [
      for (final f in files)
        if (f is Map<String, Object?>) f,
    ];
  }

  /// The first match of [q], or null.
  Future<Map<String, Object?>?> find(
    String q, {
    String fields = 'id',
    bool spaces = false,
  }) async {
    final all = await list(q, fields: fields, spaces: spaces, pageSize: 1);
    return all.isEmpty ? null : all.first;
  }

  /// The query for [name] (not trashed) inside [folder].
  static String inFolder(String name, String folder) =>
      "name = '${_quote(name)}' and '${_quote(folder)}' in parents "
      'and trashed = false';

  /// The backup [name] this [ref] points at (the cached id when alive, else
  /// the one in the folder), with [fields]; null when there is none. Never
  /// creates anything.
  Future<Map<String, Object?>?> resolve(
    DriveRef ref,
    String name, {
    required String fields,
  }) async {
    final cached = ref.fileId;
    if (cached != null) {
      final f = await meta(cached, fields: fields);
      if (f != null) return f;
    }
    if (!await alive(ref.folderId)) return null;
    return find(inFolder(name, ref.folderId), fields: fields);
  }

  /// Copies [id] to [name] in [folder], keeping [modified]; the new id.
  Future<String> copy(
    String id,
    String name,
    String folder,
    Object? modified,
  ) async => _id(
    await send(
      'POST',
      DriveBackup._at(d._api, 'files/$id/copy', {'fields': 'id'}),
      json: {
        'name': name,
        'parents': [folder],
        'modifiedTime': ?modified,
      },
    ),
  );

  /// Deletes [id] for good (no trash).
  Future<void> delete(String id) async {
    await send('DELETE', DriveBackup._at(d._api, 'files/$id'));
  }

  /// Sets Keep Forever on a revision.
  Future<void> pin(String id, String revision, {required bool on}) async {
    await send(
      'PATCH',
      DriveBackup._at(d._api, 'files/$id/revisions/$revision', {
        'fields': 'id',
      }),
      json: {'keepForever': on},
    );
  }

  /// Streams the body of [uri] into [to] (through `<to>.part`). Redirects are
  /// not followed: the token never leaves the API host. A status other than
  /// 200 is [DriveHttpException]; a wrong byte count, [FormatException].
  Future<void> fetch(Uri uri, File to, {int? size}) async {
    final part = File('${to.path}.part');
    try {
      final req = await client.openUrl('GET', uri).timeout(d.timeout);
      req.followRedirects = false;
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final res = await req.close().timeout(d.timeout);
      if (res.statusCode != 200) {
        final text = await res
            .transform(utf8.decoder)
            .join()
            .timeout(d.timeout);
        Object? body;
        try {
          body = text.isEmpty ? null : jsonDecode(text);
        } on FormatException {
          // The status alone is enough.
        }
        throw _error(res.statusCode, body);
      }
      var count = 0;
      final limit = d._transferLimit(size);
      final clock = Stopwatch()..start();
      // A stall (no bytes for [timeout]) or a body slower than the limit fails
      // the stream itself, so the sink is never closed while bound to it.
      final body = res
          .timeout(
            d.timeout,
            onTimeout: (s) {
              s.addError(TimeoutException('Download stalled'));
              s.close();
            },
          )
          .map((chunk) {
            if (clock.elapsed > limit) {
              throw TimeoutException('Download too slow');
            }
            count += chunk.length;
            return chunk;
          });
      final sink = part.openWrite();
      try {
        await sink.addStream(body);
      } finally {
        await sink.close();
      }
      if (size != null && count != size) {
        throw const FormatException('Incomplete download');
      }
      await part.rename(to.path);
    } finally {
      if (part.existsSync()) part.deleteSync();
    }
  }

  /// The app's [name] folder in My Drive, created when missing.
  Future<String> folder(String name) async {
    final found = await find(
      "name = '${_quote(name)}' and mimeType = '${DriveBackup._folderMime}' "
      'and trashed = false',
      spaces: true,
    );
    if (found != null) return _id(found);
    final r = await send(
      'POST',
      DriveBackup._at(d._api, 'files', {'fields': 'id'}),
      json: {'name': name, 'mimeType': DriveBackup._folderMime},
    );
    return _id(r);
  }

  /// Uploads [file]; the ref with the ids actually used. A same-named file
  /// the ref did not know is never overwritten (`exists`, ADR-0053).
  Future<({DriveRef ref, bool exists})> put(
    DriveRef ref,
    File file, {
    required String folderName,
    required String fileName,
  }) async {
    final cached = ref.fileId;
    if (cached != null && await alive(cached)) {
      await upload('PATCH', 'files/$cached', const {}, file);
      return (ref: ref, exists: false);
    }
    var folder = ref.folderId;
    if (!await alive(folder)) folder = await this.folder(folderName);
    final found = await find(inFolder(fileName, folder));
    if (found != null) {
      return (
        ref: DriveRef(
          account: ref.account,
          folderId: folder,
          fileId: _id(found),
        ),
        exists: true,
      );
    }
    final id = await upload('POST', 'files', {
      'name': fileName,
      'parents': [folder],
      'mimeType': DriveBackup._zipMime,
    }, file);
    return (
      ref: DriveRef(account: ref.account, folderId: folder, fileId: id),
      exists: false,
    );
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
