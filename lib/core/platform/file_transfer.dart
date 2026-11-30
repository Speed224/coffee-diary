import 'dart:io';

/// A place the automatic backup writes to: an opaque platform reference (a
/// content URI on Android, a bookmark on iOS) and a label to show.
class BackupLocation {
  /// Creates a location.
  const BackupLocation({required this.ref, required this.label});

  /// Reads a location saved by [toJson].
  factory BackupLocation.fromJson(Map<String, Object?> j) =>
      BackupLocation(ref: j['ref']! as String, label: j['label']! as String);

  /// The platform reference.
  final String ref;

  /// What to show the user.
  final String label;

  /// The JSON form (device-local state, never exported).
  Map<String, Object?> toJson() => {'ref': ref, 'label': label};
}

/// How writing the backup file went.
enum BackupWriteStatus {
  /// Written.
  ok,

  /// The location is gone or access was lost.
  unavailable,

  /// Another problem; retry later.
  failed,
}

/// The picked location does not allow a durable grant.
class BackupLocationRejected implements Exception {
  /// Creates the exception.
  const BackupLocationRejected();
}

/// Share, save, open and backup-location access through the OS (ADR-0019).
///
/// The platform channel implementation lives next to this interface (S2);
/// `DataTransfer` and the backup service depend on the interface only.
abstract interface class FileTransfer {
  /// Opens the system share sheet for [file].
  Future<void> share(File file, {required String mimeType});

  /// Opens the system "save as" picker; false when cancelled.
  Future<bool> saveAs(
    File file, {
    required String fileName,
    required String mimeType,
  });

  /// Opens the system file picker; a local copy of the pick, null when
  /// cancelled.
  Future<File?> openFile();

  /// Lets the user pick where the automatic backup goes; null when cancelled.
  Future<BackupLocation?> chooseBackupLocation({required String fileName});

  /// Writes [file] to [at], replacing the previous backup there.
  Future<({BackupWriteStatus status, BackupLocation? refreshed})> writeBackup(
    BackupLocation at,
    File file,
  );

  /// Gives up the durable access to [at].
  Future<void> releaseBackupLocation(BackupLocation at);

  /// Starts background work (iOS task id); null on Android.
  Future<int?> beginBackgroundWork();

  /// Ends the background work started by [beginBackgroundWork].
  Future<void> endBackgroundWork(int? id);
}
