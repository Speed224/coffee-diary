import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/backup/drive_backup.dart';
import 'package:coffee_diary/core/platform/google_auth.dart';

/// One item in the fake Drive.
class FakeDriveItem {
  FakeDriveItem(this.name, this.mimeType, this.parents);

  final String name;
  final String mimeType;
  final List<String> parents;
  bool trashed = false;

  /// The current content (the head revision).
  List<int> bytes = const [];

  /// Drive's `modifiedTime` (UTC); set on every content change.
  DateTime modifiedTime = DateTime.utc(2026);

  /// Overrides the `size` Drive reports (a lying size); null = the byte count.
  int? reportedSize;

  /// Every content version, oldest first; the last one is the head.
  final List<FakeDriveRevision> revisions = [];

  /// The head revision id, or null before any content.
  String? get headRevisionId => revisions.isEmpty ? null : revisions.last.id;
}

/// One revision of a [FakeDriveItem].
class FakeDriveRevision {
  FakeDriveRevision(this.id, this.bytes, this.modifiedTime);

  final String id;
  final List<int> bytes;
  final DateTime modifiedTime;
  bool keepForever = false;
}

/// A request the server saw.
class FakeDriveRequest {
  FakeDriveRequest(this.method, this.uri, this.body);

  final String method;
  final Uri uri;

  /// The decoded request body ('' when empty or not text).
  final String body;

  String get path => uri.path;

  @override
  String toString() => '$method $path';
}

/// A tiny in-memory Drive v3 on a loopback [HttpServer]: about, files
/// get/list/create/copy/delete, `alt=media` downloads, revisions
/// (list/get/update) and resumable uploads (each upload adds a revision).
/// Records `METHOD path` per request ([log], [requests]); [failNext] scripts
/// error answers (status, reason) for the next requests.
class FakeDriveServer {
  FakeDriveServer._(this._server) {
    _server.listen(_handle);
  }

  /// Starts a server on a free loopback port.
  static Future<FakeDriveServer> start() async =>
      FakeDriveServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;

  /// The account email `about` returns.
  String email = 'me@example.com';

  /// Items by id.
  final Map<String, FakeDriveItem> items = {};

  /// `METHOD path` of every request, in order.
  final List<String> log = [];

  /// Every request with its query and body, in order (same order as [log]).
  final List<FakeDriveRequest> requests = [];

  /// Requests that can change a file's content: any call under `/upload/`
  /// (create, PATCH of a known file, PUT of the bytes). Empty = nothing was
  /// written to Drive.
  List<String> get uploadRequests =>
      log.where((l) => l.split(' ').last.startsWith('/upload/')).toList();

  /// The PATCH/PUT subset of [uploadRequests]: content overwrites.
  List<String> get contentWrites => uploadRequests
      .where((l) => l.startsWith('PATCH ') || l.startsWith('PUT '))
      .toList();

  /// Forgets the recorded requests (not the items).
  void clearLog() {
    log.clear();
    requests.clear();
    auth.clear();
  }

  /// When true, downloading a non-head revision that is not `keepForever`
  /// answers 403 (`downloadNotAllowed`), like Drive for some revisions.
  bool revisionsNeedPin = false;

  /// Whether `files.copy` keeps the `modifiedTime` the request sends (else the
  /// copy gets "now").
  bool copyKeepsModifiedTime = true;

  /// Bearer tokens seen, in order.
  final List<String?> auth = [];

  /// How long the upload (PUT) answer waits: a slow network.
  Duration putDelay = Duration.zero;

  /// How many upload bodies (PUT) are answered 500 without storing anything,
  /// after the upload session was started: a partial upload.
  int failPuts = 0;

  /// Error answers for the next requests: (status, Drive reason or null).
  final List<(int, String?)> failNext = [];

  final Map<String, (String?, Map<String, Object?>)> _sessions = {};
  var _ids = 0;
  var _revs = 0;
  var _tick = 0;

  /// A strictly increasing UTC time, so default ordering is deterministic.
  DateTime _now() => DateTime.utc(2026, 6).add(Duration(minutes: ++_tick));

  String get _base => 'http://127.0.0.1:${_server.port}';

  /// A client pointed at this server.
  DriveBackup client(
    GoogleAuth auth, {
    Duration minUploadTime = const Duration(seconds: 5),
    int uploadBytesPerSecond = 32 * 1024,
  }) => DriveBackup(
    auth: auth,
    apiBase: Uri.parse('$_base/drive/v3'),
    uploadBase: Uri.parse('$_base/upload/drive/v3'),
    timeout: const Duration(seconds: 5),
    minUploadTime: minUploadTime,
    uploadBytesPerSecond: uploadBytesPerSecond,
  );

  /// Adds an item; returns its id. [bytes] (a file's first revision) and
  /// [modifiedTime] (default: the next fake clock tick) are optional.
  String add(
    String name,
    String mimeType, {
    List<String> parents = const [],
    List<int>? bytes,
    DateTime? modifiedTime,
  }) {
    final id = 'id${++_ids}';
    final item = FakeDriveItem(name, mimeType, parents)
      ..modifiedTime = modifiedTime ?? _now();
    items[id] = item;
    if (bytes != null) setContent(id, bytes, modifiedTime: item.modifiedTime);
    return id;
  }

  /// Simulates an upload: sets the content of [id] and adds one revision.
  /// Returns the new revision id.
  String setContent(String id, List<int> bytes, {DateTime? modifiedTime}) {
    final item = items[id]!;
    final at = modifiedTime ?? _now();
    final rev = FakeDriveRevision('r${++_revs}', List.of(bytes), at);
    item.revisions.add(rev);
    item.bytes = rev.bytes;
    item.modifiedTime = at;
    return rev.id;
  }

  /// Ids of the non-trashed items named [name] (any parent), oldest first.
  List<String> idsNamed(String name) => [
    for (final e in items.entries)
      if (e.value.name == name && !e.value.trashed) e.key,
  ];

  /// Stops the server.
  Future<void> close() => _server.close(force: true);

  Future<void> _handle(HttpRequest req) async {
    final body = await req.fold<List<int>>([], (a, b) => a..addAll(b));
    final path = req.uri.path;
    log.add('${req.method} $path');
    requests.add(FakeDriveRequest(req.method, req.uri, _text(body)));
    auth.add(req.headers.value(HttpHeaders.authorizationHeader));
    final res = req.response;
    Future<void> json(Object o, [int status = 200]) {
      res
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(o));
      return res.close();
    }

    if (failNext.isNotEmpty) {
      final (status, reason) = failNext.removeAt(0);
      return json({
        'error': {
          'code': status,
          'errors': [
            if (reason != null) {'reason': reason},
          ],
        },
      }, status);
    }
    final parts = path.split('/');
    final id = parts.last;
    final media = req.uri.queryParameters['alt'] == 'media';
    Future<void> bytesOf(List<int> data) {
      res
        ..statusCode = 200
        ..headers.contentType = ContentType.binary
        ..add(data);
      return res.close();
    }

    final sub = RegExp(
      r'^/drive/v3/files/([^/]+)/(copy|revisions)(?:/([^/]+))?$',
    ).firstMatch(path);
    if (sub != null) {
      final item = items[sub.group(1)];
      if (item == null) return json({'error': <String, Object?>{}}, 404);
      final rid = sub.group(3);
      switch ((req.method, sub.group(2), rid)) {
        case ('POST', 'copy', null):
          final m = jsonDecode(_text(body)) as Map<String, Object?>;
          final at = copyKeepsModifiedTime && m['modifiedTime'] != null
              ? DateTime.parse(m['modifiedTime']! as String).toUtc()
              : null;
          final copy = add(
            (m['name'] as String?) ?? item.name,
            item.mimeType,
            parents: ((m['parents'] as List?) ?? item.parents).cast<String>(),
            bytes: item.bytes,
            modifiedTime: at,
          );
          return json({'id': copy});
        case ('GET', 'revisions', null):
          return json({
            'revisions': [for (final r in item.revisions) _revision(item, r)],
          });
        case ('GET', 'revisions', final rid?):
          final rev = item.revisions.where((r) => r.id == rid).firstOrNull;
          if (rev == null) return json({'error': <String, Object?>{}}, 404);
          if (!media) return json(_revision(item, rev));
          final isHead = rev.id == item.headRevisionId;
          if (revisionsNeedPin && !isHead && !rev.keepForever) {
            return json({
              'error': {
                'code': 403,
                'errors': [
                  {'reason': 'downloadNotAllowed'},
                ],
              },
            }, 403);
          }
          return bytesOf(rev.bytes);
        case ('PATCH', 'revisions', final rid?):
          final rev = item.revisions.where((r) => r.id == rid).firstOrNull;
          if (rev == null) return json({'error': <String, Object?>{}}, 404);
          final m = jsonDecode(_text(body)) as Map<String, Object?>;
          rev.keepForever = (m['keepForever'] as bool?) ?? rev.keepForever;
          return json(_revision(item, rev));
      }
      return json({'error': <String, Object?>{}}, 404);
    }
    switch ((req.method, path)) {
      case ('GET', '/drive/v3/about'):
        return json({
          'user': {'emailAddress': email},
        });
      case ('GET', '/drive/v3/files'):
        final found = _query(req.uri.queryParameters['q']!);
        return json({
          'files': [for (final i in found) _file(i, items[i]!)],
        });
      case ('POST', '/drive/v3/files'):
        final m = jsonDecode(utf8.decode(body)) as Map<String, Object?>;
        return json({
          'id': add(m['name']! as String, m['mimeType']! as String),
        });
      case ('GET', _) when path.startsWith('/drive/v3/files/'):
        final item = items[id];
        if (item == null) return json({'error': <String, Object?>{}}, 404);
        if (media) return bytesOf(item.bytes);
        return json(_file(id, item));
      case ('DELETE', _) when path.startsWith('/drive/v3/files/'):
        if (items.remove(id) == null) {
          return json({'error': <String, Object?>{}}, 404);
        }
        res.statusCode = 204;
        return res.close();
      case ('POST' || 'PATCH', _) when path.startsWith('/upload/drive/v3/'):
        final m = jsonDecode(utf8.decode(body)) as Map<String, Object?>;
        final session = 's${_sessions.length}';
        _sessions[session] = (req.method == 'PATCH' ? id : null, m);
        res.headers.set('location', '$_base/upload/session/$session');
        return json(const {});
      case ('PUT', _) when path.startsWith('/upload/session/'):
        await Future<void>.delayed(putDelay);
        if (failPuts > 0) {
          failPuts--;
          _sessions.remove(id);
          return json({'error': <String, Object?>{}}, 500);
        }
        final (target, meta) = _sessions.remove(id)!;
        final fileId =
            target ??
            add(
              meta['name']! as String,
              meta['mimeType']! as String,
              parents: (meta['parents']! as List).cast<String>(),
            );
        setContent(fileId, body);
        return json({'id': fileId});
    }
    return json({'error': <String, Object?>{}}, 404);
  }

  static String _text(List<int> body) {
    try {
      return utf8.decode(body);
    } on FormatException {
      return '';
    }
  }

  static Map<String, Object?> _file(String id, FakeDriveItem item) {
    final isFolder = item.mimeType == 'application/vnd.google-apps.folder';
    return {
      'id': id,
      'name': item.name,
      'trashed': item.trashed,
      'modifiedTime': item.modifiedTime.toIso8601String(),
      if (!isFolder) 'size': '${item.reportedSize ?? item.bytes.length}',
      if (item.headRevisionId != null) 'headRevisionId': item.headRevisionId,
    };
  }

  static Map<String, Object?> _revision(
    FakeDriveItem item,
    FakeDriveRevision r,
  ) => {
    'id': r.id,
    'modifiedTime': r.modifiedTime.toIso8601String(),
    'size':
        '${r.id == item.headRevisionId ? item.reportedSize ?? r.bytes.length : r.bytes.length}',
    'keepForever': r.keepForever,
  };

  /// Supports the two queries the client sends.
  Iterable<String> _query(String q) {
    final name = RegExp(r"name = '((?:[^'\\]|\\.)*)'").firstMatch(q)!.group(1);
    final parent = RegExp(r"'([^']+)' in parents").firstMatch(q)?.group(1);
    final folder = q.contains('google-apps.folder');
    return items.entries
        .where(
          (e) =>
              e.value.name == name &&
              !e.value.trashed &&
              (folder
                  ? e.value.mimeType == 'application/vnd.google-apps.folder'
                  : e.value.parents.contains(parent)),
        )
        .map((e) => e.key);
  }
}
