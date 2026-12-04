import 'dart:async';
import 'dart:io';

import 'package:coffee_diary/core/backup/backup_service.dart';
import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/backup/drive_backup.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/platform/google_auth.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_drive_server.dart';
import '../../helpers/fake_file_transfer.dart';
import '../../helpers/fake_google_auth.dart';
import '../../helpers/fake_timers.dart';
import '../../helpers/temp_dir.dart';

// Plain test(): no widget binding, so real loopback HTTP works.
void main() {
  late FakeDriveServer server;
  late FakeGoogleAuth auth;
  late FakeFileTransfer files;
  late FakeTimers timers;
  late MemoryBackupStateStore store;
  late StreamController<void> changes;
  late BackupService service;

  BackupService makeService() {
    final dir = createTestDir();
    return BackupService(
      store: store,
      files: files,
      drive: server.client(auth),
      buildBackup: () async =>
          File('${dir.path}/${BackupService.fileName}')..writeAsStringSync('z'),
      changes: changes.stream,
      startTimer: timers.startTimer,
    );
  }

  setUp(() async {
    server = await FakeDriveServer.start();
    auth = FakeGoogleAuth();
    files = FakeFileTransfer();
    timers = FakeTimers();
    store = MemoryBackupStateStore();
    changes = StreamController<void>.broadcast(sync: true);
    service = makeService();
  });

  /// Fires the debounce timer and waits for that backup to end.
  Future<void> fire() async {
    timers.fireNext();
    expect(service.state.running, isTrue);
    await service.states.firstWhere((s) => !s.running);
  }

  tearDown(() async {
    service.dispose();
    await changes.close();
    await server.close();
  });

  test('Drive goes through the API, a folder through the files', () async {
    await service.start();
    await service.chooseLocation(BackupTarget.drive);
    final drive = service.state.location!;
    expect(DriveBackup.owns(drive), isTrue);
    expect(DriveRef.parse(drive.ref)!.fileId, isNotNull);
    expect(files.writes, isEmpty);

    files.chosen = const BackupLocation(ref: 'content://t', label: 'Docs');
    await service.chooseLocation(BackupTarget.folder);
    expect(files.writes.single.ref, 'content://t');
    // Leaving Drive revokes its access.
    expect(auth.revoked, ['me@example.com']);
  });

  test(
    're-picking the same account keeps the grant; another revokes it',
    () async {
      await service.start();
      auth.account = 'a@example.com';
      await service.chooseLocation(BackupTarget.drive);
      await service.chooseLocation(BackupTarget.drive);
      expect(auth.revoked, isEmpty);
      auth.account = 'b@example.com';
      await service.chooseLocation(BackupTarget.drive);
      expect(auth.revoked, ['a@example.com']);
    },
  );

  test(
    'offline waits: pending and auto stay, the next change retries',
    () async {
      await service.start();
      await service.chooseLocation(BackupTarget.drive);
      auth.failure = GoogleAuthFailure.offline;
      changes.add(null);
      await fire();
      expect(service.state.lastError, BackupError.offline);
      expect(service.state.failing, isFalse);
      expect(service.state.pending, isTrue);
      expect(service.state.auto, isTrue);

      auth.failure = null;
      changes.add(null);
      expect(timers.active, isNotNull);
      await fire();
      expect(service.state.lastError, isNull);
      expect(service.state.pending, isFalse);
    },
  );

  test('targets offer Drive only when auth is available', () async {
    expect(await service.targets(), {BackupTarget.drive, BackupTarget.folder});
    auth.available = false;
    expect(await service.targets(), {BackupTarget.folder});
  });

  group('a write that does not finish keeps what was saved', () {
    /// A backed-up state: the success is recorded and the remote file holds
    /// a sentinel to tell it from a later upload.
    Future<String> backedUp() async {
      await service.start();
      await service.chooseLocation(BackupTarget.drive);
      final fileId = DriveRef.parse(service.state.location!.ref)!.fileId!;
      server.items[fileId]!.bytes = [7];
      return fileId;
    }

    test('a failed upload body: reported, remote and state intact, the next '
        'change retries', () async {
      final fileId = await backedUp();
      final saved = service.state;
      expect(saved.lastSuccessAt, isNotNull);
      server.failPuts = 1;
      changes.add(null);
      await fire();
      expect(service.state.lastError, BackupError.failed);
      expect(service.state.failing, isTrue);
      expect(service.state.pending, isTrue);
      expect(service.state.location, saved.location);
      expect(service.state.lastSuccessAt, saved.lastSuccessAt);
      expect(server.items[fileId]!.bytes, [7]);

      changes.add(null);
      await fire();
      expect(service.state.lastError, isNull);
      expect(server.items[fileId]!.bytes, 'z'.codeUnits);
    });

    test('a revoked grant: unavailable, no more automatic writes, the '
        'last success is kept; backing up again after re-auth works', () async {
      final fileId = await backedUp();
      final saved = service.state;
      auth.failure = GoogleAuthFailure.needsUser;
      changes.add(null);
      await fire();
      expect(service.state.lastError, BackupError.unavailable);
      expect(service.state.pending, isTrue);
      expect(service.state.lastSuccessAt, saved.lastSuccessAt);
      expect(server.items[fileId]!.bytes, [7]);
      changes.add(null);
      expect(timers.active, isNull);

      auth.failure = null;
      final s = await service.backUpNow();
      expect(s.lastError, isNull);
      expect(s.pending, isFalse);
      expect(server.items[fileId]!.bytes, 'z'.codeUnits);
    });

    test(
      'a full Drive: storageFull is reported and the remote is intact',
      () async {
        final fileId = await backedUp();
        server.failNext.addAll([(403, 'storageQuotaExceeded')]);
        changes.add(null);
        await fire();
        expect(service.state.lastError, BackupError.storageFull);
        expect(service.state.pending, isTrue);
        expect(server.items[fileId]!.bytes, [7]);
      },
    );
  });

  group('another backup is already on Drive (ADR-0053)', () {
    late String file;
    late String folder;

    setUp(() {
      folder = server.add('Coffee Diary', 'application/vnd.google-apps.folder');
      file = server.add(
        BackupService.fileName,
        'application/zip',
        parents: [folder],
        bytes: [7],
      );
    });

    test('connecting holds the backup: no upload after a change, the debounce, '
        'the app going to background or a restart', () async {
      await service.start();
      final r = await service.chooseLocation(BackupTarget.drive);
      expect((r.existing! as DriveBackupVersion).fileId, file);
      expect(r.state.paused, isTrue);
      expect(r.state.auto, isTrue);
      expect(DriveRef.parse(r.state.location!.ref)!.fileId, file);
      expect(server.uploadRequests, isEmpty);

      changes.add(null);
      expect(timers.active, isNull);
      service.appHidden();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // A new service on the same store (the app restarted).
      service.dispose();
      service = makeService();
      await service.start();
      expect(service.state.paused, isTrue);
      expect(timers.active, isNull);
      service.appHidden();
      service.appResumed();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(timers.active, isNull);
      expect(server.uploadRequests, isEmpty);
      expect(server.items[file]!.bytes, [7]);
    });

    test('the same account and file id again is no hold: it writes', () async {
      await service.start();
      await service.resume(); // no-op, not paused
      await service.chooseLocation(BackupTarget.drive);
      await service.resume(keepPrevious: false);
      server.clearLog();
      final r = await service.chooseLocation(BackupTarget.drive);
      expect(r.existing, isNull);
      expect(r.state.paused, isFalse);
      expect(server.items[file]!.bytes, 'z'.codeUnits);
    });

    test('picking the same Drive file again while held offers the guard again '
        'and writes nothing', () async {
      await service.start();
      await service.chooseLocation(BackupTarget.drive);
      expect(service.state.paused, isTrue);
      final r = await service.chooseLocation(BackupTarget.drive);
      expect((r.existing! as DriveBackupVersion).fileId, file);
      expect(r.state.paused, isTrue);
      expect(store.state.paused, isTrue);
      expect(server.uploadRequests, isEmpty);
      expect(server.items[file]!.bytes, [7]);
    });

    test('resume copies the backup before the flag clears; the first write '
        'follows; no copy without keepPrevious', () async {
      await service.start();
      await service.chooseLocation(BackupTarget.drive);
      await service.resume();
      expect(service.state.paused, isFalse);
      expect(server.contentWrites, isEmpty);
      final copies = server.idsNamed(BackupService.previousFileName);
      expect(server.items[copies.single]!.bytes, [7]);
      final copyAt = server.log.indexWhere((l) => l.endsWith('/copy'));
      expect(copyAt, isNonNegative);

      await service.backUpNow();
      expect(server.items[file]!.bytes, 'z'.codeUnits);
      expect(server.items[copies.single]!.bytes, [7]);
      expect(
        server.log.indexWhere((l) => l.startsWith('PATCH /upload/')),
        greaterThan(copyAt),
      );
    });

    test('resume(keepPrevious: false) makes no copy', () async {
      await service.start();
      await service.chooseLocation(BackupTarget.drive);
      await service.resume(keepPrevious: false);
      expect(service.state.paused, isFalse);
      expect(server.idsNamed(BackupService.previousFileName), isEmpty);
      expect(server.log.where((l) => l.endsWith('/copy')), isEmpty);
    });

    test('a failed copy keeps the backup paused and writes nothing', () async {
      await service.start();
      await service.chooseLocation(BackupTarget.drive);
      server.failNext.addAll([(500, null), (500, null)]);
      await expectLater(service.resume(), throwsA(isA<DriveFailure>()));
      expect(service.state.paused, isTrue);
      expect(store.state.paused, isTrue);
      expect(server.uploadRequests, isEmpty);
      expect(server.items[file]!.bytes, [7]);
    });
  });

  test(
    'a run that finds an unknown backup pauses instead of writing',
    () async {
      await service.start();
      await service.chooseLocation(BackupTarget.drive);
      final at = service.state.location!;
      // The cached file id is lost: only the folder is known.
      final ref = DriveRef.parse(at.ref)!;
      final folderOnly = BackupLocation(
        ref: DriveRef(account: ref.account, folderId: ref.folderId).ref,
        label: at.label,
      );
      store.state = store.state.copyWith(location: folderOnly);
      service.dispose();
      service = makeService();
      await service.start();
      server.items[ref.fileId!]!.bytes = [7];
      server.clearLog();
      changes.add(null);
      await fire();
      expect(service.state.paused, isTrue);
      expect(service.state.lastError, isNull);
      expect(service.state.pending, isTrue);
      expect(server.contentWrites, isEmpty);
      expect(server.items[ref.fileId!]!.bytes, [7]);
    },
  );
}
