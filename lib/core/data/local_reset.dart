import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backup/backup_providers.dart';
import '../backup/backup_service.dart';
import '../export/data_transfer.dart';
import '../export/export_providers.dart';

/// "Reset local data" (ADR-0041): deletes everything stored on this phone
/// but never the backups.
///
/// The order is the safety: the automatic backup is paused (and the flag
/// saved) before anything is deleted, so no trigger can replace the user's
/// one rolling backup file with an empty database. When pausing fails,
/// nothing is deleted.
class LocalReset {
  /// Creates the reset on the app's [backup] service and [transfer].
  const LocalReset({required this._backup, required this._transfer});

  final BackupService _backup;
  final DataTransfer _transfer;

  /// Pauses the automatic backup, then deletes the local data
  /// ([DataTransfer.wipeLocalData]). Throws when either step fails; a failed
  /// delete leaves the database untouched and the backup paused.
  Future<void> run() async {
    await _backup.pause();
    await _transfer.wipeLocalData();
  }
}

/// The local reset of the app.
final localResetProvider = Provider<LocalReset>(
  (ref) => LocalReset(
    backup: ref.watch(backupServiceProvider),
    transfer: ref.watch(dataTransferProvider),
  ),
);
