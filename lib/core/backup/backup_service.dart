import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../platform/file_transfer.dart';
import 'backup_state.dart';
import 'drive_backup.dart';

/// The folder the backup file lives in (a brand name, never translated).
const String backupFolderName = 'Coffee Diary';

/// Keeps one rolling backup file up to date at a user-chosen location
/// (ADR-0021): it writes 2 minutes after the last change, at once when the
/// app leaves the foreground, and on the next start when a change was still
/// pending. Pure Dart: clock, timers, store, files and the change stream are
/// injected.
class BackupService {
  /// Creates the service. [buildBackup] writes the ZIP to a local file;
  /// [changes] emits whenever data changed; [drive] is the optional Google
  /// Drive location (ADR-0037).
  BackupService({
    required this._store,
    required this._files,
    required this._buildBackup,
    required this._changes,
    this._drive,
    DateTime Function()? now,
    Timer Function(Duration, void Function())? startTimer,
  }) : _now = now ?? DateTime.now,
       _startTimer = startTimer ?? Timer.new;

  /// How long after the last change the backup is written.
  static const Duration debounce = Duration(minutes: 2);

  /// The name of the rolling backup file.
  static const String fileName = 'coffee-diary-backup.zip';

  /// The Drive copy kept before a confirmed overwrite (ADR-0053).
  static const String previousFileName = 'coffee-diary-backup (previous).zip';

  final BackupStateStore _store;
  final FileTransfer _files;
  final DriveBackup? _drive;
  final Future<File> Function() _buildBackup;
  final Stream<void> _changes;
  final DateTime Function() _now;
  final Timer Function(Duration, void Function()) _startTimer;

  final StreamController<BackupState> _controller =
      StreamController<BackupState>.broadcast();
  StreamSubscription<void>? _subscription;
  Timer? _timer;
  BackupState _state = const BackupState();
  int _generation = 0;
  Future<void>? _current;
  bool _runAgain = false;
  Future<void> _saves = Future<void>.value();
  bool _disposed = false;

  /// The current state, then every change of it.
  Stream<BackupState> get states {
    late final StreamController<BackupState> out;
    StreamSubscription<BackupState>? inner;
    out = StreamController<BackupState>(
      // Subscribe in the same turn as the first event: nothing is lost
      // between "the current state" and "every change of it".
      onListen: () {
        out.add(_state);
        inner = _controller.stream.listen(out.add, onDone: out.close);
      },
      onCancel: () => inner?.cancel(),
    );
    return out.stream;
  }

  /// The current state.
  BackupState get state => _state;

  bool get _canAuto =>
      _state.auto &&
      !_state.paused &&
      _state.location != null &&
      _state.lastError != BackupError.unavailable;

  /// Where the backup can go on this device; always has `folder`.
  Future<Set<BackupTarget>> targets() async {
    final drive = _drive;
    return {
      if (drive != null && await drive.isAvailable()) BackupTarget.drive,
      BackupTarget.folder,
    };
  }

  /// Loads the saved state and starts watching changes; a change still
  /// pending from a previous run is backed up after the debounce.
  Future<void> start() async {
    _state = (await _store.load()).copyWith(running: false);
    if (_disposed) return;
    _emit();
    _subscription = _changes.listen((_) => _onChange());
    if (_state.pending && _canAuto) _arm();
  }

  /// The app left the foreground: back up now (inside background work).
  void appHidden() {
    _timer?.cancel();
    _timer = null;
    if (_state.pending && _canAuto) unawaited(_runInBackground());
  }

  /// The app is back in the foreground.
  void appResumed() {
    if (_state.pending && _canAuto && !(_timer?.isActive ?? false)) _arm();
  }

  /// Lets the user pick the location, turns automatic backup on and writes
  /// once. Returns the new state (unchanged when cancelled). `existing` is a
  /// backup there (Drive or folder) that this location did not write itself:
  /// the location is kept but paused and nothing is written (ADR-0053); the
  /// caller offers Restore or Replace. Throws [BackupLocationRejected] when
  /// the location cannot be kept, and a `GoogleAuthException` when Drive
  /// access could not be given.
  Future<({BackupState state, FoundBackup? existing})> chooseLocation(
    BackupTarget target,
  ) async {
    final choice = await _choose(target);
    if (choice == null) return (state: _state, existing: null);
    final picked = choice.location;
    final old = _state.location;
    if (old != null &&
        old.ref != picked.ref &&
        !DriveRef.sameAccount(old.ref, picked.ref)) {
      await _safe(_release(old));
    }
    // A backup found while held is shown again, even when it is the file this
    // location already knows: picking it is no consent to overwrite it.
    final existing = _state.paused || _isUnknown(old, picked, choice.existing)
        ? choice.existing
        : null;
    _timer?.cancel();
    await _commit(
      _state.copyWith(
        location: picked,
        auto: true,
        lastError: null,
        paused: existing != null ? true : null,
      ),
    );
    // Paused (ADR-0041): picking a place is no consent to overwrite a backup
    // that may already be there.
    if (!_state.paused) await _run();
    return (state: _state, existing: existing);
  }

  /// Whether [found] is a file the [old] location did not already write:
  /// on Drive another account or file id, for a folder another folder (an
  /// iOS bookmark of the same folder may differ: the guard shows, the safe
  /// side).
  static bool _isUnknown(
    BackupLocation? old,
    BackupLocation picked,
    FoundBackup? found,
  ) {
    if (found == null) return false;
    if (found is! DriveBackupVersion) return old?.ref != picked.ref;
    final before = old == null ? null : DriveRef.parse(old.ref);
    final now = DriveRef.parse(picked.ref);
    return before == null ||
        now == null ||
        before.account != now.account ||
        before.fileId != found.fileId;
  }

  /// Turns automatic backup on or off.
  Future<void> setAuto(bool on) async {
    await _commit(_state.copyWith(auto: on));
    if (!on) {
      _timer?.cancel();
      _timer = null;
    } else if (_state.pending && _canAuto) {
      _arm();
    }
  }

  /// Backs up now, whatever "automatic", "paused" and a previous
  /// `unavailable` say. Needs a location.
  Future<BackupState> backUpNow() async {
    if (_state.location == null) throw StateError('No backup location');
    _timer?.cancel();
    _timer = null;
    await _run(manual: true);
    return _state;
  }

  /// Stops every automatic write until [resume] (local reset, ADR-0041):
  /// cancels the debounce, waits for a write in flight (it holds the data
  /// from before), then saves the flag. Throws when the flag cannot be saved,
  /// so the caller deletes nothing.
  Future<void> pause() async {
    _timer?.cancel();
    _timer = null;
    await _commit(_state.copyWith(paused: true));
    try {
      await _current;
    } on Object catch (e) {
      debugPrint('Backup before pause failed: $e');
    }
    final strict = _saves.then((_) => _store.save(_state));
    _saves = strict.then((_) {}, onError: (Object _) {});
    await strict;
  }

  /// Lets automatic backup run again: pending changes are written after the
  /// debounce and replace the backup file. On Drive, [keepPrevious] first
  /// saves the backup there as a copy (ADR-0053); a `DriveFailure` leaves the
  /// backup paused. Not paused: nothing happens.
  Future<void> resume({bool keepPrevious = true}) async {
    if (!_state.paused) return;
    final at = _state.location;
    if (keepPrevious && at != null && DriveBackup.owns(at)) {
      await _driveOf(at)
          .keepPrevious(at, fileName: fileName, previousName: previousFileName);
    }
    await _commit(_state.copyWith(paused: false));
    if (_state.pending && _canAuto) _arm();
  }

  /// The backups on Google Drive, newest first. Throws [DriveFailure];
  /// [StateError] without a Drive location.
  Future<List<DriveBackupVersion>> driveVersions() {
    final at = _state.location;
    return _driveOf(at)
        .versions(at!, fileName: fileName, previousName: previousFileName);
  }

  /// Copies [backup] of the current location to the local file [to]: a Drive
  /// version is downloaded (throws [DriveFailure]), a folder's backup is read
  /// through the platform. [StateError] without a matching location.
  Future<void> downloadBackup(FoundBackup backup, File to) {
    final at = _state.location;
    if (backup is DriveBackupVersion) {
      return _driveOf(at).download(at!, backup, to);
    }
    if (at == null || DriveBackup.owns(at)) {
      throw StateError('No folder location');
    }
    return _files.readBackup(
      at,
      to,
      fileName: fileName,
      folderName: backupFolderName,
    );
  }

  DriveBackup _driveOf(BackupLocation? at) {
    final drive = _drive;
    if (at == null || !DriveBackup.owns(at) || drive == null) {
      throw StateError('No Google Drive location');
    }
    return drive;
  }

  /// Gives the location up: no more automatic backups, no error to show.
  Future<void> forgetLocation() async {
    final old = _state.location;
    _timer?.cancel();
    _timer = null;
    if (old != null) await _safe(_release(old));
    await _commit(
      _state.copyWith(location: null, auto: false, lastError: null),
    );
  }

  /// Stops watching and cancels the timer.
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    _subscription = null;
    _timer?.cancel();
    _timer = null;
    _controller.close();
  }

  void _onChange() {
    _generation++;
    if (!_state.pending) unawaited(_commit(_state.copyWith(pending: true)));
    if (_canAuto) _arm();
  }

  void _arm() {
    _timer?.cancel();
    _timer = _startTimer(debounce, () => unawaited(_run()));
  }

  Future<void> _runInBackground() async {
    int? task;
    try {
      task = await _files.beginBackgroundWork();
    } on Exception {
      // Best effort: run anyway.
    }
    try {
      await _run();
    } finally {
      await _safe(_files.endBackgroundWork(task));
    }
  }

  /// Runs a backup; never two at once (a trigger during a run makes it run
  /// again once it ends). Only a [manual] run writes while paused.
  Future<void> _run({bool manual = false}) {
    final current = _current;
    if (current != null) {
      _runAgain = true;
      return current;
    }
    return _current = _loop(manual).whenComplete(() => _current = null);
  }

  Future<void> _loop(bool manual) async {
    int generation;
    do {
      // Checked before every build: a timer that already fired or a queued
      // run never writes once paused.
      if (_state.paused && !manual) return;
      _runAgain = false;
      generation = _generation;
      await _runOnce(generation);
      // Again only when data changed since this run started.
    } while (_runAgain && _generation != generation && !_disposed);
  }

  Future<void> _runOnce(int generation) async {
    final location = _state.location;
    if (location == null || _disposed) return;
    await _commit(_state.copyWith(running: true));
    var error = BackupError.failed;
    var ok = false;
    var held = false;
    BackupLocation? refreshed;
    try {
      final file = await _buildBackup();
      final result = await _write(location, file);
      refreshed = result.refreshed;
      switch (result.status) {
        case BackupWriteStatus.ok:
          ok = true;
        case BackupWriteStatus.unavailable:
          error = BackupError.unavailable;
        case BackupWriteStatus.failed:
          error = BackupError.failed;
        case BackupWriteStatus.offline:
          error = BackupError.offline;
        case BackupWriteStatus.storageFull:
          error = BackupError.storageFull;
        case BackupWriteStatus.exists:
          // A backup this location did not write: hold, never overwrite.
          held = true;
      }
    } on Exception {
      error = BackupError.failed;
    } finally {
      // Also when an Error propagates: never leave `running` set.
      final now = _now();
      final base = _state.copyWith(running: false, lastAttemptAt: now);
      // The user may have changed the location while writing: keep their
      // choice.
      if (_state.location?.ref != location.ref) {
        await _commit(base);
      } else {
        await _commit(
          ok
              ? base.copyWith(
                  lastSuccessAt: now,
                  lastError: null,
                  location: refreshed ?? location,
                  pending: _generation == generation ? false : base.pending,
                )
              : held
              ? base.copyWith(
                  paused: true,
                  location: refreshed ?? location,
                  lastError: null,
                )
              : base.copyWith(lastError: error),
        );
      }
    }
  }

  Future<BackupChoice?> _choose(BackupTarget target) {
    final drive = _drive;
    if (target == BackupTarget.drive && drive != null) {
      return drive.choose(folderName: backupFolderName, fileName: fileName);
    }
    return _files.chooseBackupLocation(
      fileName: fileName,
      folderName: backupFolderName,
    );
  }

  Future<({BackupWriteStatus status, BackupLocation? refreshed})> _write(
    BackupLocation at,
    File file,
  ) {
    final drive = _drive;
    return DriveBackup.owns(at)
        ? drive?.write(
                at,
                file,
                folderName: backupFolderName,
                fileName: fileName,
              ) ??
              Future.value((
                status: BackupWriteStatus.unavailable,
                refreshed: null,
              ))
        : _files.writeBackup(at, file);
  }

  Future<void> _release(BackupLocation at) {
    if (!DriveBackup.owns(at)) return _files.releaseBackupLocation(at);
    return _drive?.release(at) ?? Future.value();
  }

  Future<void> _commit(BackupState next) {
    _state = next;
    _emit();
    return _saves = _saves.then((_) => _persist(next));
  }

  Future<void> _persist(BackupState state) async {
    try {
      await _store.save(state);
    } on Exception catch (e) {
      debugPrint('Backup state not saved: $e');
    }
  }

  void _emit() {
    if (!_controller.isClosed) _controller.add(_state);
  }

  Future<void> _safe(Future<void> action) async {
    try {
      await action;
    } on Exception {
      // Best effort.
    }
  }
}
