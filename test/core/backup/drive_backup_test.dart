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

  group('restore (ADR-0053)', () {
    const previousName = 'coffee-diary-backup (previous).zip';
    final t0 = DateTime.utc(2026, 3, 1, 10);

    /// An existing backup in the app folder, as left by another install.
    ({String folder, String file}) existingBackup(List<int> bytes) {
      final folder = server.add('Coffee Diary', _folderMime);
      final file = server.add(
        'coffee-diary-backup.zip',
        'application/zip',
        parents: [folder],
        bytes: bytes,
        modifiedTime: t0,
      );
      return (folder: folder, file: file);
    }

    Future<List<DriveBackupVersion>> versions(BackupLocation at) =>
        drive.versions(
          at,
          fileName: 'coffee-diary-backup.zip',
          previousName: previousName,
        );

    Future<void> keepPrevious(BackupLocation at) => drive.keepPrevious(
      at,
      fileName: 'coffee-diary-backup.zip',
      previousName: previousName,
    );

    test('reinstall: choose finds the old backup and a write never replaces '
        'it (owner incident)', () async {
      final old = existingBackup([7, 7, 7]);
      final choice = (await drive.choose(
        folderName: 'Coffee Diary',
        fileName: 'coffee-diary-backup.zip',
      ))!;
      expect(choice.existing!.fileId, old.file);
      expect(choice.existing!.kind, DriveVersionKind.current);
      expect(choice.existing!.modifiedTime, t0);
      expect(choice.existing!.size, 3);
      expect(DriveRef.parse(choice.location.ref)!.fileId, old.file);
      expect(server.uploadRequests, isEmpty);

      // A location that does not know the file (no cached id) must not PATCH.
      final folderOnly = BackupLocation(
        ref: DriveRef(account: 'me@example.com', folderId: old.folder).ref,
        label: 'x',
      );
      final r = await write(folderOnly);
      expect(r.status, BackupWriteStatus.exists);
      expect(DriveRef.parse(r.refreshed!.ref)!.fileId, old.file);
      expect(server.contentWrites, isEmpty);
      expect(server.uploadRequests, isEmpty);
      expect(server.items[old.file]!.bytes, [7, 7, 7]);
    });

    test('keepPrevious twice leaves one copy with the latest bytes and '
        'modifiedTime; the source is untouched', () async {
      final old = existingBackup([1]);
      final at = (await drive.choose(
        folderName: 'Coffee Diary',
        fileName: 'coffee-diary-backup.zip',
      ))!.location;
      await keepPrevious(at);
      final t1 = DateTime.utc(2026, 4, 2, 8);
      server.setContent(old.file, [2, 2], modifiedTime: t1);
      await keepPrevious(at);

      final copies = server.idsNamed(previousName);
      expect(copies, hasLength(1));
      final copy = server.items[copies.single]!;
      expect(copy.bytes, [2, 2]);
      expect(copy.modifiedTime, t1);
      expect(copy.parents, [old.folder]);
      expect(server.items[old.file]!.bytes, [2, 2]);
      expect(server.items[old.file]!.modifiedTime, t1);
    });

    test(
      'versions: current, revisions and the previous copy, newest first',
      () async {
        final old = existingBackup([1]);
        server.setContent(old.file, [
          2,
          2,
        ], modifiedTime: DateTime.utc(2026, 3, 5));
        server.setContent(old.file, [
          3,
          3,
          3,
        ], modifiedTime: DateTime.utc(2026, 3, 9));
        server.add(
          previousName,
          'application/zip',
          parents: [old.folder],
          bytes: [9, 9, 9, 9],
          modifiedTime: DateTime.utc(2026, 3, 7),
        );
        final at = (await drive.choose(
          folderName: 'Coffee Diary',
          fileName: 'coffee-diary-backup.zip',
        ))!.location;

        final v = await versions(at);
        expect(v.map((e) => e.kind), [
          DriveVersionKind.current,
          DriveVersionKind.previous,
          DriveVersionKind.revision,
          DriveVersionKind.revision,
        ]);
        expect(v.map((e) => e.modifiedTime), [
          DateTime.utc(2026, 3, 9),
          DateTime.utc(2026, 3, 7),
          DateTime.utc(2026, 3, 5),
          t0,
        ]);
        expect(v.map((e) => e.size), [3, 4, 2, 1]);
        expect(v[0].revisionId, isNull);
        expect(v[2].revisionId, isNotNull);
        // The head revision is not listed twice.
        expect(
          v.where(
            (e) => e.revisionId == server.items[old.file]!.headRevisionId,
          ),
          isEmpty,
        );
      },
    );

    test('versions is empty before any backup exists', () async {
      final at = await choose();
      expect(await versions(at), isEmpty);
    });

    test('download writes exact bytes; a pin-needing revision is pinned then '
        'unpinned, an already pinned one stays pinned', () async {
      final old = existingBackup([1, 1]);
      server.setContent(old.file, [2, 2, 2]);
      server.revisionsNeedPin = true;
      final at = (await drive.choose(
        folderName: 'Coffee Diary',
        fileName: 'coffee-diary-backup.zip',
      ))!.location;
      final v = await versions(at);
      final dir = createTestDir().path;

      final current = File('$dir/current.zip');
      await drive.download(at, v.first, current);
      expect(current.readAsBytesSync(), [2, 2, 2]);
      expect(File('${current.path}.part').existsSync(), isFalse);

      final rev = v.last;
      expect(rev.kind, DriveVersionKind.revision);
      final item = server.items[old.file]!;
      server.clearLog();
      final out = File('$dir/rev.zip');
      await drive.download(at, rev, out);
      expect(out.readAsBytesSync(), [1, 1]);
      expect(item.revisions.first.keepForever, isFalse);
      expect(
        server.requests.where((r) => r.method == 'PATCH').map((r) => r.body),
        ['{"keepForever":true}', '{"keepForever":false}'],
      );

      // Already pinned by the user: downloads straight and stays pinned.
      item.revisions.first.keepForever = true;
      server.clearLog();
      final again = File('$dir/rev2.zip');
      final pinned = DriveBackupVersion(
        fileId: rev.fileId,
        kind: rev.kind,
        modifiedTime: rev.modifiedTime,
        revisionId: rev.revisionId,
        size: rev.size,
        keepForever: true,
      );
      await drive.download(at, pinned, again);
      expect(again.readAsBytesSync(), [1, 1]);
      expect(item.revisions.first.keepForever, isTrue);
      expect(server.log.where((l) => l.startsWith('PATCH')), isEmpty);
    });

    test('a size mismatch or a failed download leaves no file', () async {
      final old = existingBackup([1, 2, 3]);
      final at = (await drive.choose(
        folderName: 'Coffee Diary',
        fileName: 'coffee-diary-backup.zip',
      ))!.location;
      final v = (await versions(at)).single;
      final out = File('${createTestDir().path}/x.zip');

      server.items[old.file]!.reportedSize = 99;
      await expectLater(
        drive.download(
          at,
          DriveBackupVersion(
            fileId: v.fileId,
            kind: v.kind,
            modifiedTime: v.modifiedTime,
            size: 99,
          ),
          out,
        ),
        throwsA(isA<DriveFailure>()),
      );
      expect(out.existsSync(), isFalse);
      expect(File('${out.path}.part').existsSync(), isFalse);

      server.failNext.add((500, null));
      await expectLater(
        drive.download(at, v, out),
        throwsA(
          isA<DriveFailure>().having(
            (e) => e.status,
            'status',
            BackupWriteStatus.failed,
          ),
        ),
      );
      expect(out.existsSync(), isFalse);
    });
  });
}
