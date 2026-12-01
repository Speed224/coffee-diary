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
  /// once. Returns the new state (unchanged when cancelled). Throws
  /// [BackupLocationRejected] when the location cannot be kept, and a
  /// `GoogleAuthException` when Drive access could not be given.
  Future<BackupState> chooseLocation(BackupTarget target) async {
    final picked = await _choose(target);
    if (picked == null) return _state;
    final old = _state.location;
    // Re-picking Drive with the same account must not revoke the new grant.
    final sameAccount =
        old != null &&
        DriveRef.parse(old.ref)?.account ==
            DriveRef.parse(picked.ref)?.account &&
        DriveBackup.owns(old);
    if (old != null && old.ref != picked.ref && !sameAccount) {
      await _safe(_release(old));
    }
    _timer?.cancel();
    await _commit(
      _state.copyWith(location: picked, auto: true, lastError: null),
    );
    await _run();
    return _state;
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

  /// Backs up now, whatever "automatic" and a previous `unavailable` say.
  /// Needs a location.
  Future<BackupState> backUpNow() async {
    if (_state.location == null) throw StateError('No backup location');
    _timer?.cancel();
    _timer = null;
    await _run();
    return _state;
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
  /// again once it ends).
  Future<void> _run() {
    final current = _current;
    if (current != null) {
      _runAgain = true;
      return current;
    }
    return _current = _loop().whenComplete(() => _current = null);
  }

  Future<void> _loop() async {
    int generation;
    do {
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
              : base.copyWith(lastError: error),
        );
      }
    }
  }

  Future<BackupLocation?> _choose(BackupTarget target) {
    final drive = _drive;
    return target == BackupTarget.drive && drive != null
        ? drive.choose(folderName: backupFolderName, fileName: fileName)
        : _files.chooseBackupLocation(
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
