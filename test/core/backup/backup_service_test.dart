import 'dart:async';
import 'dart:io';

import 'package:coffee_diary/core/backup/backup_service.dart';
import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_file_transfer.dart';
import '../../helpers/fake_timers.dart';
import '../../helpers/temp_dir.dart';

const _loc = BackupLocation(ref: 'ref-1', label: 'Drive · b.zip');

void main() {
  late FakeFileTransfer files;
  late FakeTimers timers;
  late MemoryBackupStateStore store;
  late StreamController<void> changes;
  late BackupService service;
  late int builds;
  Future<void>? buildGate;
  Object? buildThrows;
  late Directory dir;
  var clock = DateTime.utc(2026, 3, 1, 12);

  BackupService make() => BackupService(
    store: store,
    files: files,
    buildBackup: () async {
      builds++;
      await buildGate;
      if (buildThrows case final error?) throw error;
      return File('${dir.path}/coffee-diary-backup.zip')
        ..writeAsStringSync('zip$builds');
    },
    changes: changes.stream,
    now: () => clock,
    startTimer: timers.startTimer,
  );

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() {
    files = FakeFileTransfer();
    timers = FakeTimers();
    store = MemoryBackupStateStore();
    changes = StreamController<void>.broadcast(sync: true);
    builds = 0;
    buildGate = null;
    buildThrows = null;
    dir = createTestDir();
    clock = DateTime.utc(2026, 3, 1, 12);
    service = make();
  });
  tearDown(() {
    service.dispose();
    changes.close();
  });

  FakeFileTransfer fake() => files;

  Future<void> setUpAuto({bool pending = false}) async {
    store.state = BackupState(location: _loc, auto: true, pending: pending);
    await service.start();
  }

  test('a start with no edits does not set pending or write', () async {
    await setUpAuto();
    await settle();
    expect(service.state.pending, isFalse);
    expect(timers.pending, isEmpty);
    expect(fake().writes, isEmpty);
  });

  test('a change writes 2 minutes after the last change', () async {
    await setUpAuto();
    changes.add(null);
    expect(service.state.pending, isTrue);
    expect(timers.active!.duration, BackupService.debounce);
    changes.add(null);
    expect(timers.pending, hasLength(1));
    timers.advance(BackupService.debounce);
    await settle();
    expect(fake().writes, [_loc]);
    expect(service.state.pending, isFalse);
    expect(service.state.lastSuccessAt, clock);
    expect(service.state.lastError, isNull);
    expect(store.state.pending, isFalse);
  });

  test('a change during the write keeps pending', () async {
    await setUpAuto();
    changes.add(null);
    final gate = Completer<void>();
    buildGate = gate.future;
    timers.advance(BackupService.debounce);
    await settle();
    expect(service.state.running, isTrue);
    changes.add(null);
    gate.complete();
    await settle();
    await settle();
    expect(service.state.running, isFalse);
    expect(service.state.pending, isTrue);
  });

  test('a programming Error propagates but never leaves running set', () async {
    await setUpAuto();
    buildThrows = StateError('bug');
    await expectLater(service.backUpNow(), throwsStateError);
    expect(service.state.running, isFalse);
    expect(store.state.running, isFalse);
    expect(service.state.lastAttemptAt, clock);
    // The service still works afterwards.
    buildThrows = null;
    await service.backUpNow();
    expect(service.state.lastError, isNull);
  });

  test('an Exception while building is a retried failure', () async {
    await setUpAuto();
    buildThrows = const FileSystemException('disk');
    await service.backUpNow();
    expect(service.state.lastError, BackupError.failed);
    expect(service.state.running, isFalse);
  });

  test('hiding the app writes now inside background work', () async {
    await setUpAuto(pending: true);
    service.appHidden();
    await settle();
    await settle();
    expect(fake().background, ['begin', 'end:7']);
    expect(fake().writes, hasLength(1));
    expect(service.state.pending, isFalse);
  });

  test('a pending start arms the debounce; resume re-arms only once', () async {
    await setUpAuto(pending: true);
    expect(timers.pending, hasLength(1));
    service.appResumed();
    expect(timers.pending, hasLength(1));
  });

  test('unavailable keeps pending and stops automatic writes', () async {
    await setUpAuto();
    fake().writeResults.add((
      status: BackupWriteStatus.unavailable,
      refreshed: null,
    ));
    changes.add(null);
    timers.advance(BackupService.debounce);
    await settle();
    expect(service.state.lastError, BackupError.unavailable);
    expect(service.state.pending, isTrue);
    changes.add(null);
    expect(timers.pending, isEmpty);
    service.appHidden();
    await settle();
    expect(fake().writes, hasLength(1));
  });

  test('backUpNow ignores auto and a previous unavailable', () async {
    store.state = const BackupState(
      location: _loc,
      lastError: BackupError.unavailable,
      pending: true,
    );
    await service.start();
    final s = await service.backUpNow();
    expect(s.lastError, isNull);
    expect(s.pending, isFalse);
    expect(fake().writes, hasLength(1));
  });

  test('backUpNow needs a location', () async {
    await service.start();
    expect(service.backUpNow(), throwsStateError);
  });

  test('failed and thrown errors are retried on the next trigger', () async {
    await setUpAuto(pending: true);
    fake().writeResults.add((
      status: BackupWriteStatus.failed,
      refreshed: null,
    ));
    timers.advance(BackupService.debounce);
    await settle();
    expect(service.state.lastError, BackupError.failed);
    expect(service.state.pending, isTrue);
    fake().writeError = Exception('boom');
    changes.add(null);
    timers.advance(BackupService.debounce);
    await settle();
    expect(service.state.lastError, BackupError.failed);
    expect(service.state.lastAttemptAt, clock);
    fake().writeError = null;
    changes.add(null);
    timers.advance(BackupService.debounce);
    await settle();
    expect(service.state.lastError, isNull);
    expect(service.state.pending, isFalse);
  });

  test('chooseLocation turns auto on, releases the old one, writes', () async {
    store.state = const BackupState(
      location: BackupLocation(ref: 'old', label: 'old'),
      lastError: BackupError.unavailable,
    );
    await service.start();
    fake().chosen = _loc;
    final s = (await service.chooseLocation(BackupTarget.folder)).state;
    expect(s.location, _loc);
    expect(s.auto, isTrue);
    expect(s.lastError, isNull);
    expect(fake().released.single.ref, 'old');
    expect(fake().writes, [_loc]);
    expect(s.lastSuccessAt, clock);
  });

  test('cancelling the pick changes nothing', () async {
    await service.start();
    final s = (await service.chooseLocation(BackupTarget.folder)).state;
    expect(s.location, isNull);
    expect(fake().writes, isEmpty);
  });

  test('setAuto off cancels the timer, on re-arms when pending', () async {
    await setUpAuto(pending: true);
    await service.setAuto(false);
    expect(timers.pending, isEmpty);
    await service.setAuto(true);
    expect(timers.pending, hasLength(1));
  });

  test('forgetLocation releases and clears auto and the error', () async {
    store.state = const BackupState(
      location: _loc,
      auto: true,
      lastError: BackupError.unavailable,
    );
    await service.start();
    await service.forgetLocation();
    expect(fake().released, [_loc]);
    expect(service.state.location, isNull);
    expect(service.state.auto, isFalse);
    expect(service.state.lastError, isNull);
    expect(store.state.location, isNull);
  });

  test(
    'two triggers during a run give one more run, never two at once',
    () async {
      await setUpAuto(pending: true);
      final a = service.backUpNow();
      final b = service.backUpNow();
      await Future.wait([a, b]);
      expect(builds, lessThanOrEqualTo(2));
      expect(fake().writes.length, builds);
    },
  );

  test(
    'killed with a pending edit: a new service writes after start',
    () async {
      await setUpAuto();
      changes.add(null);
      await settle();
      expect(store.state.pending, isTrue);
      // The process dies: the timer never fires; a second service starts on the
      // same store.
      service.dispose();
      final second = make();
      addTearDown(second.dispose);
      await second.start();
      expect(second.state.pending, isTrue);
      expect(timers.active!.duration, BackupService.debounce);
      timers.advance(BackupService.debounce);
      await settle();
      expect(fake().writes, hasLength(1));
      expect(store.state.pending, isFalse);
    },
  );

  test('a location that is gone pauses automatic writes for good', () async {
    await setUpAuto(pending: true);
    fake().writeResults.add((
      status: BackupWriteStatus.unavailable,
      refreshed: null,
    ));
    timers.advance(BackupService.debounce);
    await settle();
    expect(service.state.lastError, BackupError.unavailable);
    service.appResumed();
    service.appHidden();
    await service.setAuto(false);
    await service.setAuto(true);
    changes.add(null);
    expect(timers.pending, isEmpty);
    expect(fake().writes, hasLength(1));
    // Choosing the location again resumes.
    fake().chosen = _loc;
    (await service.chooseLocation(BackupTarget.folder)).state;
    expect(service.state.lastError, isNull);
    changes.add(null);
    expect(timers.pending, hasLength(1));
  });

  group('pause (ADR-0041)', () {
    test(
      'no automatic trigger writes while paused, also after a restart',
      () async {
        await setUpAuto();
        await service.pause();
        expect(store.state.paused, isTrue);
        changes.add(null);
        expect(service.state.pending, isTrue);
        expect(timers.pending, isEmpty);
        timers.advance(BackupService.debounce * 3);
        service.appHidden();
        service.appResumed();
        await settle();
        expect(fake().writes, isEmpty);
        // Next start: the saved pending change is not backed up either.
        service.dispose();
        service = make();
        await service.start();
        expect(service.state.paused, isTrue);
        service.appHidden();
        await settle();
        expect(timers.pending, isEmpty);
        expect(fake().writes, isEmpty);
      },
    );

    test(
      'pause cancels the debounce and waits for a write in flight',
      () async {
        await setUpAuto();
        changes.add(null);
        final armed = timers.active!;
        await service.pause();
        expect(armed.isActive, isFalse);
        // A write already running finishes (it holds the data from before).
        changes.add(null);
        await service.resume();
        final gate = Completer<void>();
        buildGate = gate.future;
        timers.advance(BackupService.debounce);
        await settle();
        expect(service.state.running, isTrue);
        var paused = false;
        unawaited(service.pause().then((_) => paused = true));
        await settle();
        expect(paused, isFalse);
        changes.add(null);
        gate.complete();
        await settle();
        await settle();
        expect(paused, isTrue);
        expect(builds, 1);
        // The change during the write is not written afterwards.
        timers.advance(BackupService.debounce);
        await settle();
        expect(builds, 1);
      },
    );

    test('a flag that cannot be saved makes pause throw', () async {
      await setUpAuto();
      store = _FailingStore(store.state);
      service.dispose();
      service = make();
      await service.start();
      await expectLater(service.pause(), throwsA(isA<FileSystemException>()));
    });

    test('backUpNow still writes; resume re-arms the pending change', () async {
      await setUpAuto();
      await service.pause();
      changes.add(null);
      await service.backUpNow();
      expect(fake().writes, [_loc]);
      expect(service.state.paused, isTrue);
      changes.add(null);
      expect(timers.pending, isEmpty);
      await service.resume();
      expect(store.state.paused, isFalse);
      expect(timers.active!.duration, BackupService.debounce);
      timers.advance(BackupService.debounce);
      await settle();
      expect(fake().writes, [_loc, _loc]);
    });

    test('choosing a location while paused does not write', () async {
      await setUpAuto();
      await service.pause();
      fake().chosen = const BackupLocation(ref: 'ref-2', label: 'Other');
      final after = (await service.chooseLocation(BackupTarget.folder)).state;
      expect(after.location!.ref, 'ref-2');
      expect(after.paused, isTrue);
      expect(fake().writes, isEmpty);
    });
  });

  group('a backup is already in the picked folder (ADR-0053)', () {
    final found = FolderBackup(
      modifiedTime: DateTime.utc(2026, 11, 20),
      size: 3,
    );

    setUp(() {
      fake()
        ..chosen = _loc
        ..found = found
        ..backupBytes = [7, 7, 7];
    });

    test('a folder this location did not write: held, nothing written, the '
        'backup returned; no automatic trigger writes', () async {
      await service.start();
      final r = await service.chooseLocation(BackupTarget.folder);
      expect(r.existing, same(found));
      expect(r.state.location, _loc);
      expect(r.state.auto, isTrue);
      expect(store.state.paused, isTrue);
      changes.add(null);
      expect(timers.pending, isEmpty);
      service.appHidden();
      await settle();
      expect(fake().writes, isEmpty);
    });

    test('another folder before is no consent either', () async {
      store.state = const BackupState(
        location: BackupLocation(ref: 'ref-0', label: 'Old'),
        auto: true,
      );
      await service.start();
      final r = await service.chooseLocation(BackupTarget.folder);
      expect(r.existing, same(found));
      expect(r.state.paused, isTrue);
      expect(fake().writes, isEmpty);
    });

    test(
      'the folder this location already writes: no guard, it writes',
      () async {
        await setUpAuto();
        final r = await service.chooseLocation(BackupTarget.folder);
        expect(r.existing, isNull);
        expect(r.state.paused, isFalse);
        expect(fake().writes, [_loc]);
      },
    );

    test('the same folder again while held shows the guard again', () async {
      await service.start();
      await service.chooseLocation(BackupTarget.folder);
      final r = await service.chooseLocation(BackupTarget.folder);
      expect(r.existing, same(found));
      expect(r.state.paused, isTrue);
      expect(fake().writes, isEmpty);
    });

    test('Restore reads the folder backup; the applied import resumes with no '
        'write until the next change', () async {
      await service.start();
      final r = await service.chooseLocation(BackupTarget.folder);
      final to = File('${dir.path}/restore/${BackupService.fileName}');
      await service.downloadBackup(r.existing!, to);
      expect(to.readAsBytesSync(), [7, 7, 7]);
      expect(fake().reads, [_loc]);
      await service.resume(keepPrevious: false);
      expect(store.state.paused, isFalse);
      expect(fake().writes, isEmpty);
      changes.add(null);
      timers.advance(BackupService.debounce);
      await settle();
      expect(fake().writes, [_loc]);
    });

    test('Replace: resume and back up now overwrite the folder', () async {
      await service.start();
      await service.chooseLocation(BackupTarget.folder);
      await service.resume();
      await service.backUpNow();
      expect(fake().writes, [_loc]);
      expect(service.state.paused, isFalse);
      expect(service.state.lastSuccessAt, clock);
    });
  });
}

class _FailingStore extends MemoryBackupStateStore {
  _FailingStore(super.state);

  @override
  Future<void> save(BackupState state) async =>
      throw const FileSystemException('read-only');
}
