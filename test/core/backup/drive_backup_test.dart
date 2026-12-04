import 'dart:io';

import 'package:coffee_diary/core/backup/drive_backup.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/platform/google_auth.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_drive_server.dart';
import '../../helpers/fake_google_auth.dart';
import '../../helpers/temp_dir.dart';

// Plain test(): the widget binding's HttpOverrides would answer every
// request with 400.
const _folderMime = 'application/vnd.google-apps.folder';

void main() {
  late FakeDriveServer server;
  late FakeGoogleAuth auth;
  late DriveBackup drive;
  late File zip;

  setUp(() async {
    server = await FakeDriveServer.start();
    auth = FakeGoogleAuth();
    drive = server.client(auth);
    zip = File('${createTestDir().path}/coffee-diary-backup.zip')
      ..writeAsBytesSync([1, 2, 3, 4, 5]);
  });
  tearDown(() => server.close());

  Future<({BackupWriteStatus status, BackupLocation? refreshed})> write(
    BackupLocation at,
  ) => drive.write(
    at,
    zip,
    folderName: 'Coffee Diary',
    fileName: 'coffee-diary-backup.zip',
  );

  Future<BackupLocation> choose() async => (await drive.choose(
    folderName: 'Coffee Diary',
    fileName: 'coffee-diary-backup.zip',
  ))!.location;

  test('choose creates the folder; the label holds the email', () async {
    final at = await choose();
    final ref = DriveRef.parse(at.ref)!;
    expect(at.label, 'Google Drive · me@example.com › Coffee Diary');
    expect(ref.account, 'me@example.com');
    expect(server.items[ref.folderId]!.mimeType, _folderMime);
    expect(server.log, contains('POST /drive/v3/files'));
    expect(auth.requests, ['true:null']);
    expect(server.auth, everyElement('Bearer tok'));
  });

  test('choose reuses the app folder; cancel returns null', () async {
    final id = server.add('Coffee Diary', _folderMime);
    expect(DriveRef.parse((await choose()).ref)!.folderId, id);
    expect(server.log, isNot(contains('POST /drive/v3/files')));
    auth.cancel = true;
    expect(
      await drive.choose(folderName: 'Coffee Diary', fileName: 'x.zip'),
      isNull,
    );
  });

  test('first write creates the file in the folder with the bytes', () async {
    final at = await choose();
    final r = await write(at);
    expect(r.status, BackupWriteStatus.ok);
    final ref = DriveRef.parse(r.refreshed!.ref)!;
    final file = server.items[ref.fileId]!;
    expect(file.parents, [ref.folderId]);
    expect(file.bytes, [1, 2, 3, 4, 5]);
    expect(r.refreshed!.label, at.label);
  });

  test('a steady write is check, PATCH and PUT only', () async {
    final at = (await write(await choose())).refreshed!;
    server.log.clear();
    zip.writeAsBytesSync([9]);
    final r = await write(at);
    expect(r, (status: BackupWriteStatus.ok, refreshed: null));
    expect(server.log, [
      startsWith('GET /drive/v3/files/'),
      startsWith('PATCH /upload/drive/v3/files/'),
      startsWith('PUT /upload/session/'),
    ]);
    expect(server.items[DriveRef.parse(at.ref)!.fileId]!.bytes, [9]);
  });

  test('a trashed folder and file are created again', () async {
    final at = (await write(await choose())).refreshed!;
    final old = DriveRef.parse(at.ref)!;
    server.items[old.folderId]!.trashed = true;
    server.items[old.fileId]!.trashed = true;
    final r = await write(at);
    final next = DriveRef.parse(r.refreshed!.ref)!;
    expect(r.status, BackupWriteStatus.ok);
    expect(next.folderId, isNot(old.folderId));
    expect(next.fileId, isNot(old.fileId));
    // A deleted (404) file id is healed the same way.
    server.items.remove(next.fileId);
    final again = await write(r.refreshed!);
    expect(DriveRef.parse(again.refreshed!.ref)!.fileId, isNot(next.fileId));
  });

  test('401 clears the token and retries once; twice is unavailable', () async {
    final at = await choose();
    auth.tokens.addAll(['old', 'new']);
    server.failNext.add((401, null));
    expect((await write(at)).status, BackupWriteStatus.ok);
    expect(auth.cleared, ['old']);

    auth.tokens.addAll(['a', 'b', 'c']);
    server.failNext.addAll([(401, null), (401, null)]);
    server.log.clear();
    expect((await write(at)).status, BackupWriteStatus.unavailable);
    expect(auth.cleared, ['old', 'a', 'b']);
    expect(server.log, hasLength(2));

    // Play services handing back the rejected token: no pointless retry.
    auth.tokens
      ..clear()
      ..addAll(['same', 'same']);
    server.failNext.add((401, null));
    expect((await write(at)).status, BackupWriteStatus.failed);
  });

  test('the upload limit scales with size; a stalled body is failed', () async {
    final at = await choose();
    server.putDelay = const Duration(milliseconds: 600);
    // 5 bytes at 1 MB/s: the 100 ms floor applies and the body times out.
    drive = server.client(
      auth,
      minUploadTime: const Duration(milliseconds: 100),
      uploadBytesPerSecond: 1 << 20,
    );
    expect((await write(at)).status, BackupWriteStatus.failed);
    // 5 bytes at 1 B/s: 5 s allowed, so the slow upload completes.
    drive = server.client(
      auth,
      minUploadTime: const Duration(milliseconds: 100),
      uploadBytesPerSecond: 1,
    );
    expect((await write(at)).status, BackupWriteStatus.ok);
  });

  test('auth and network failures map to unavailable and offline', () async {
    final at = await choose();
    auth.failure = GoogleAuthFailure.needsUser;
    expect((await write(at)).status, BackupWriteStatus.unavailable);
    auth.failure = GoogleAuthFailure.offline;
    expect((await write(at)).status, BackupWriteStatus.offline);
    auth.failure = null;
    await server.close();
    expect((await write(at)).status, BackupWriteStatus.offline);
  });

  test('a full Drive is storageFull; a 500 is failed', () async {
    final at = await choose();
    server.failNext.add((403, 'storageQuotaExceeded'));
    expect((await write(at)).status, BackupWriteStatus.storageFull);
    server.failNext.add((500, null));
    expect((await write(at)).status, BackupWriteStatus.failed);
  });
}
