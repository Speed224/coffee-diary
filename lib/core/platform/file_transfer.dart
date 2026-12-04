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

/// A backup file already at a location the user just picked, one this
/// location did not write itself (ADR-0053): it is never overwritten before
/// the user chooses.
abstract interface class FoundBackup {
  /// When it was saved; null when the location does not say.
  DateTime? get modifiedTime;

  /// Bytes; null when the location does not say.
  int? get size;
}

/// A backup file found in a picked folder.
class FolderBackup implements FoundBackup {
  /// Creates the description.
  const FolderBackup({this.modifiedTime, this.size});

  @override
  final DateTime? modifiedTime;

  @override
  final int? size;
}

/// A picked backup location and the backup file already there, if any.
typedef BackupChoice = ({BackupLocation location, FoundBackup? existing});

/// How writing the backup file went.
enum BackupWriteStatus {
  /// Written.
  ok,

  /// The location is gone or access was lost.
  unavailable,

  /// Another problem; retry later.
  failed,

  /// No network (Drive); retried on the next trigger, not an error to show
  /// in red.
  offline,

  /// No space left at the location; retried on the next trigger.
  storageFull,

  /// Drive only: a backup file the location did not know is already there;
  /// nothing was written. The native channels never send it (a folder's
  /// found backup is reported by [FileTransfer.chooseBackupLocation]).
  exists,
}

/// Where the automatic backup can go (ADR-0036).
enum BackupTarget {
  /// Google Drive through the Drive API (Android with Play services,
  /// ADR-0037).
  drive,

  /// A folder: a "Coffee Diary" folder is created or reused inside the pick.
  folder,
}

/// How saving an image to the photo gallery went.
enum GallerySaveStatus {
  /// Saved.
  saved,

  /// The OS cannot do it without a storage permission (Android 8 and 9):
  /// the caller offers the "save as" picker instead.
  unsupported,

  /// The user refused photo library access (iOS).
  denied,
}

/// The picked location does not allow a durable grant.
class BackupLocationRejected implements Exception {
  /// Creates the exception.
  const BackupLocationRejected();
}

/// Share, save, open, backup-location access and web links through the OS
/// (ADR-0019).
///
/// [ChannelFileTransfer] is the implementation; `DataTransfer` and the backup
/// service depend on the interface only.
abstract interface class FileTransfer {
  /// Opens the system share sheet for [file]; [text] (a message, e.g. a coffee
  /// import link) travels with it.
  Future<void> share(File file, {required String mimeType, String? text});

  /// Opens the system "save as" picker; false when cancelled.
  Future<bool> saveAs(
    File file, {
    required String fileName,
    required String mimeType,
  });

  /// Adds the PNG [bytes] to the photo gallery as [fileName] (Android:
  /// Pictures/[album]; iOS: the photo library, add-only).
  Future<GallerySaveStatus> saveImageToGallery(
    Uint8List bytes, {
    required String fileName,
    required String album,
  });

  /// Opens the system file picker; a local copy of the pick, null when
  /// cancelled.
  Future<File?> openFile();

  /// Lets the user pick a folder for the automatic backup; null when
  /// cancelled. The platform creates or reuses a [folderName] folder inside
  /// the pick and creates an empty [fileName] there when missing; a
  /// non-empty [fileName] already there is left untouched and returned as
  /// `existing` (ADR-0053).
  Future<BackupChoice?> chooseBackupLocation({
    required String fileName,
    required String folderName,
  });

  /// Copies the [fileName] backup in the [folderName] folder of [at] to the
  /// local file [to] (in the app's temporary directory). Throws when it is
  /// missing or unreadable.
  Future<void> readBackup(
    BackupLocation at,
    File to, {
    required String fileName,
    required String folderName,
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

  /// Opens the https [url] in the system browser; false when no app can open
  /// it. The app itself loads nothing.
  Future<bool> openUrl(String url);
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
  Future<void> share(File file, {required String mimeType, String? text}) =>
      _invoke<void>('share', {
        'path': file.path,
        'mimeType': mimeType,
        'text': ?text,
      });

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
  Future<GallerySaveStatus> saveImageToGallery(
    Uint8List bytes, {
    required String fileName,
    required String album,
  }) async {
    final name = await _invoke<String>('saveImageToGallery', {
      'bytes': bytes,
      'fileName': fileName,
      'album': album,
    });
    return GallerySaveStatus.values.firstWhere(
      (s) => s.name == name,
      orElse: () => throw PlatformException(code: 'io', message: name),
    );
  }

  @override
  Future<File?> openFile() async {
    final path = await _invoke<String>('openFile');
    return path == null ? null : File(path);
  }

  @override
  Future<BackupChoice?> chooseBackupLocation({
    required String fileName,
    required String folderName,
  }) async {
    final map = await _invoke<Map<Object?, Object?>>('chooseBackupLocation', {
      'fileName': fileName,
      'folderName': folderName,
    });
    final ref = map?['ref'];
    final label = map?['label'];
    if (ref is! String || label is! String) return null;
    final found = map?['existing'];
    return (
      location: BackupLocation(ref: ref, label: label),
      existing: found is Map
          ? FolderBackup(
              modifiedTime: switch (found['modified']) {
                final int ms => DateTime.fromMillisecondsSinceEpoch(
                  ms,
                  isUtc: true,
                ),
                _ => null,
              },
              size: switch (found['size']) {
                final int n => n,
                _ => null,
              },
            )
          : null,
    );
  }

  @override
  Future<void> readBackup(
    BackupLocation at,
    File to, {
    required String fileName,
    required String folderName,
  }) => _invoke<void>('readBackup', {
    'ref': at.ref,
    'path': to.path,
    'fileName': fileName,
    'folderName': folderName,
  });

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

  @override
  Future<bool> openUrl(String url) async =>
      await _invoke<bool>('openUrl', {'url': url}) ?? false;
}

/// The file transfer; tests override it with `FakeFileTransfer`.
final fileTransferProvider = Provider<FileTransfer>(
  (ref) => const ChannelFileTransfer(),
);
