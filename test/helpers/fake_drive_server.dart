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
  List<int> bytes = const [];
}

/// A tiny in-memory Drive v3 on a loopback [HttpServer]: about, files
/// get/list/create and resumable uploads. Records `METHOD path` per request;
/// [failNext] scripts error answers (status, reason) for the next requests.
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

  /// Adds an item; returns its id.
  String add(String name, String mimeType, {List<String> parents = const []}) {
    final id = 'id${++_ids}';
    items[id] = FakeDriveItem(name, mimeType, parents);
    return id;
  }

  /// Stops the server.
  Future<void> close() => _server.close(force: true);

  Future<void> _handle(HttpRequest req) async {
    final body = await req.fold<List<int>>([], (a, b) => a..addAll(b));
    final path = req.uri.path;
    log.add('${req.method} $path');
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
    switch ((req.method, path)) {
      case ('GET', '/drive/v3/about'):
        return json({
          'user': {'emailAddress': email},
        });
      case ('GET', '/drive/v3/files'):
        final found = _query(req.uri.queryParameters['q']!);
        return json({
          'files': [
            for (final i in found.take(1)) {'id': i},
          ],
        });
      case ('POST', '/drive/v3/files'):
        final m = jsonDecode(utf8.decode(body)) as Map<String, Object?>;
        return json({
          'id': add(m['name']! as String, m['mimeType']! as String),
        });
      case ('GET', _) when path.startsWith('/drive/v3/files/'):
        final item = items[id];
        if (item == null) return json({'error': <String, Object?>{}}, 404);
        return json({'id': id, 'trashed': item.trashed});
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
        items[fileId]!.bytes = body;
        return json({'id': fileId});
    }
    return json({'error': <String, Object?>{}}, 404);
  }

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
