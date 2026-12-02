import 'dart:convert';
import 'dart:io';

import '../platform/file_transfer.dart';

/// Why the last automatic backup did not complete.
enum BackupError {
  /// The location is gone or access was lost; writing stops until the user
  /// picks it again or backs up by hand.
  unavailable,

  /// Another problem; retried on the next trigger.
  failed,

  /// No network (Drive): waiting, not failing; retried on the next trigger.
  offline,

  /// No space left at the location; retried on the next trigger.
  storageFull,
}

const Object _keep = Object();

/// Device-local state of the automatic backup (ADR-0021). Never exported: it
/// describes this phone's grant and history.
class BackupState {
  /// Creates a state; the default is "never set up".
  const BackupState({
    this.location,
    this.auto = false,
    this.pending = false,
    this.lastSuccessAt,
    this.lastAttemptAt,
    this.lastError,
    this.running = false,
    this.paused = false,
  });

  /// Reads a state saved by [toJson]; never throws (anything unreadable falls
  /// back to its default).
  factory BackupState.fromJson(Map<String, Object?> j) {
    BackupLocation? location;
    final loc = j['location'];
    if (loc is Map) {
      final ref = loc['ref'];
      final label = loc['label'];
      if (ref is String && label is String) {
        location = BackupLocation(ref: ref, label: label);
      }
    }
    DateTime? date(Object? v) => v is int
        ? DateTime.fromMillisecondsSinceEpoch(v, isUtc: true).toLocal()
        : null;
    final error = j['lastError'];
    return BackupState(
      location: location,
      auto: j['auto'] == true && location != null,
      pending: j['pending'] == true,
      lastSuccessAt: date(j['lastSuccessAt']),
      lastAttemptAt: date(j['lastAttemptAt']),
      lastError: BackupError.values.where((e) => e.name == error).firstOrNull,
      paused: j['paused'] == true,
    );
  }

  /// Where the backup goes; null until the user picks it.
  final BackupLocation? location;

  /// Whether the backup runs by itself.
  final bool auto;

  /// Whether there are changes not yet backed up.
  final bool pending;

  /// When a backup last completed.
  final DateTime? lastSuccessAt;

  /// When a backup was last tried.
  final DateTime? lastAttemptAt;

  /// The error of the last attempt; null when it worked.
  final BackupError? lastError;

  /// Whether a backup is being written now (memory only, not saved).
  final bool running;

  /// Whether automatic backup is held after a local reset (ADR-0041), so the
  /// backup file keeps the data from before it. Only explicit user actions
  /// write until it is cleared.
  final bool paused;

  /// How long waiting for the network stays neutral before it is an error.
  static const Duration offlineGrace = Duration(days: 7);

  /// Whether the last attempt failed in a way to show as an error (red) at
  /// [now]: waiting for the network is not one, until the last backup is
  /// older than [offlineGrace]. The one rule for every red status.
  bool failingAt(DateTime now) => switch (lastError) {
    null => false,
    BackupError.offline =>
      lastSuccessAt != null && now.difference(lastSuccessAt!) > offlineGrace,
    _ => true,
  };

  /// [failingAt] now.
  bool get failing => failingAt(DateTime.now());

  /// The JSON form (everything but [running]).
  Map<String, Object?> toJson() => {
    'location': location?.toJson(),
    'auto': auto,
    'pending': pending,
    'lastSuccessAt': lastSuccessAt?.toUtc().millisecondsSinceEpoch,
    'lastAttemptAt': lastAttemptAt?.toUtc().millisecondsSinceEpoch,
    'lastError': lastError?.name,
    'paused': paused,
  };

  /// A copy with the given fields replaced; pass null to clear a nullable one.
  BackupState copyWith({
    Object? location = _keep,
    bool? auto,
    bool? pending,
    Object? lastSuccessAt = _keep,
    Object? lastAttemptAt = _keep,
    Object? lastError = _keep,
    bool? running,
    bool? paused,
  }) => BackupState(
    location: identical(location, _keep)
        ? this.location
        : location as BackupLocation?,
    auto: auto ?? this.auto,
    pending: pending ?? this.pending,
    lastSuccessAt: identical(lastSuccessAt, _keep)
        ? this.lastSuccessAt
        : lastSuccessAt as DateTime?,
    lastAttemptAt: identical(lastAttemptAt, _keep)
        ? this.lastAttemptAt
        : lastAttemptAt as DateTime?,
    lastError: identical(lastError, _keep)
        ? this.lastError
        : lastError as BackupError?,
    running: running ?? this.running,
    paused: paused ?? this.paused,
  );
}

/// Where the [BackupState] is kept.
abstract interface class BackupStateStore {
  /// The saved state; a default one when there is none or it is unreadable.
  Future<BackupState> load();

  /// Saves [state].
  Future<void> save(BackupState state);
}

/// Keeps the state in `<support>/backup_state.json` (written to a temporary
/// file, then renamed). Outside the database and the export on purpose.
class FileBackupStateStore implements BackupStateStore {
  /// Creates the store; [supportDir] comes from `path_provider`.
  const FileBackupStateStore(this._supportDir);

  final Future<Directory> Function() _supportDir;

  /// The file name inside the support directory.
  static const String fileName = 'backup_state.json';

  @override
  Future<BackupState> load() async {
    try {
      final file = File('${(await _supportDir()).path}/$fileName');
      if (!file.existsSync()) return const BackupState();
      final json = jsonDecode(await file.readAsString());
      if (json is! Map) return const BackupState();
      return BackupState.fromJson(json.cast<String, Object?>());
    } on FormatException {
      return const BackupState();
    } on FileSystemException {
      return const BackupState();
    }
  }

  @override
  Future<void> save(BackupState state) async {
    final dir = await _supportDir();
    await dir.create(recursive: true);
    final tmp = File('${dir.path}/$fileName.tmp');
    await tmp.writeAsString(jsonEncode(state.toJson()), flush: true);
    await tmp.rename('${dir.path}/$fileName');
  }
}

/// Keeps the state in memory (tests).
class MemoryBackupStateStore implements BackupStateStore {
  /// Creates a store holding [state].
  MemoryBackupStateStore([this.state = const BackupState()]);

  /// What is stored.
  BackupState state;

  @override
  Future<BackupState> load() async => state;

  @override
  Future<void> save(BackupState state) async => this.state = state;
}
