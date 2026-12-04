import 'dart:async';
import 'dart:io';

import 'package:coffee_diary/core/backup/drive_backup.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_google_auth.dart';
import '../../helpers/temp_dir.dart';

// Plain test(): real loopback HTTP (R16 review: a stalled download used to
// fail inside the sink close).
void main() {
  test('a download that stalls mid-body fails fast: DriveFailure, no .part, '
      'no target, no uncaught async error', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final hangs = Completer<void>();
    server.listen((req) async {
      req.response.contentLength = 100;
      req.response.add([1, 2, 3, 4, 5]);
      await req.response.flush();
      await hangs.future; // never sends the other 95 bytes
    });
    final drive = DriveBackup(
      auth: FakeGoogleAuth(),
      apiBase: Uri.parse('http://127.0.0.1:${server.port}/drive/v3'),
      timeout: const Duration(milliseconds: 300),
    );
    final out = File('${createTestDir().path}/x.zip');
    final uncaught = <Object>[];
    Object? thrown;

    await runZonedGuarded(() async {
      try {
        await drive
            .download(
              const BackupLocation(
                ref: 'gdrive:me@example.com?folder=F&file=X',
                label: 'Drive',
              ),
              DriveBackupVersion(
                fileId: 'X',
                kind: DriveVersionKind.current,
                modifiedTime: DateTime.utc(2026),
                size: 100,
              ),
              out,
            )
            .timeout(const Duration(seconds: 5));
      } on Object catch (e) {
        thrown = e;
      }
      // Let a stray async error surface before the zone ends.
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }, (e, _) => uncaught.add(e));

    hangs.complete();
    await server.close(force: true);

    expect(thrown, isA<DriveFailure>());
    expect(out.existsSync(), isFalse);
    expect(File('${out.path}.part').existsSync(), isFalse);
    expect(uncaught, isEmpty);
  });
}
