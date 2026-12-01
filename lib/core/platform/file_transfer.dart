import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Where the automatic backup can go (ADR-0036).
enum BackupTarget {
  /// One document on Google Drive (Android, only when its provider exists).
  drive,

  /// A folder: a "Coffee Diary" folder is created or reused inside the pick.
  folder,
}

/// The picked location does not allow a durable grant.
class BackupLocationRejected implements Exception {
  /// Creates the exception.
  const BackupLocationRejected();
}

/// Share, save, open and backup-location access through the OS (ADR-0019).
///
/// [ChannelFileTransfer] is the implementation; `DataTransfer` and the backup
/// service depend on the interface only.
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

  /// The places the backup can go on this device; always has `folder`.
  Future<Set<BackupTarget>> backupTargets();

  /// Lets the user pick where the automatic backup goes; null when cancelled.
  ///
  /// For [BackupTarget.folder] the platform creates or reuses a [folderName]
  /// folder inside the pick and puts [fileName] there.
  Future<BackupLocation?> chooseBackupLocation({
    required String fileName,
    required String folderName,
    BackupTarget target = BackupTarget.folder,
  });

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

/// The [FileTransfer] on the `coffee_diary/files` platform channel.
///
/// Unlike keep-awake, nothing is swallowed: these are user-visible actions
/// and the caller reports a failure. A refused durable grant becomes
/// [BackupLocationRejected]; every other [PlatformException] propagates.
class ChannelFileTransfer implements FileTransfer {
  /// Creates the transfer; [channel] is injectable for tests.
  const ChannelFileTransfer({this.channel = defaultChannel});

  /// The channel the native side listens on.
  static const MethodChannel defaultChannel = MethodChannel(
    'coffee_diary/files',
  );

  /// The channel used.
  final MethodChannel channel;

  Future<T?> _invoke<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      if (e.code == 'notPersistable') throw const BackupLocationRejected();
      rethrow;
    }
  }

  @override
  Future<void> share(File file, {required String mimeType}) =>
      _invoke<void>('share', {'path': file.path, 'mimeType': mimeType});

  @override
  Future<bool> saveAs(
    File file, {
    required String fileName,
    required String mimeType,
  }) async =>
      await _invoke<bool>('saveAs', {
        'path': file.path,
        'fileName': fileName,
        'mimeType': mimeType,
      }) ??
      false;

  @override
  Future<File?> openFile() async {
    final path = await _invoke<String>('openFile');
    return path == null ? null : File(path);
  }

  @override
  Future<Set<BackupTarget>> backupTargets() async {
    try {
      final names = await _invoke<List<Object?>>('backupTargets');
      final targets = {
        for (final t in BackupTarget.values)
          if (names?.contains(t.name) ?? false) t,
      };
      return {...targets, BackupTarget.folder};
    } on MissingPluginException {
      return {BackupTarget.folder};
    }
  }

  @override
  Future<BackupLocation?> chooseBackupLocation({
    required String fileName,
    required String folderName,
    BackupTarget target = BackupTarget.folder,
  }) async {
    final map = await _invoke<Map<Object?, Object?>>('chooseBackupLocation', {
      'fileName': fileName,
      'folderName': folderName,
      'target': target.name,
    });
    final ref = map?['ref'];
    final label = map?['label'];
    if (ref is! String || label is! String) return null;
    return BackupLocation(ref: ref, label: label);
  }

  @override
  Future<({BackupWriteStatus status, BackupLocation? refreshed})> writeBackup(
    BackupLocation at,
    File file,
  ) async {
    final map = await _invoke<Map<Object?, Object?>>('writeBackup', {
      'path': file.path,
      'ref': at.ref,
    });
    final name = map?['status'];
    final status = BackupWriteStatus.values.firstWhere(
      (s) => s.name == name,
      orElse: () => BackupWriteStatus.failed,
    );
    final ref = map?['ref'];
    return (
      status: status,
      refreshed: ref is String && ref != at.ref
          ? BackupLocation(ref: ref, label: at.label)
          : null,
    );
  }

  @override
  Future<void> releaseBackupLocation(BackupLocation at) =>
      _invoke<void>('releaseBackupLocation', {'ref': at.ref});

  @override
  Future<int?> beginBackgroundWork() => _invoke<int>('beginBackgroundWork');

  @override
  Future<void> endBackgroundWork(int? id) async {
    if (id == null) return;
    await _invoke<void>('endBackgroundWork', {'id': id});
  }
}

/// The file transfer; tests override it with `FakeFileTransfer`.
final fileTransferProvider = Provider<FileTransfer>(
  (ref) => const ChannelFileTransfer(),
);
