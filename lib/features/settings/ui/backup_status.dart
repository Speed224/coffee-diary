import 'package:intl/intl.dart';

import '../../../core/backup/backup_state.dart';
import '../../../core/backup/drive_backup.dart';
import '../../../core/brew/brew_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/numbers.dart';

/// The one-line status of the automatic backup, for the Settings row and the
/// data page: running, paused (after a local reset, ADR-0041), error, off,
/// last backup or "no backup yet".
///
/// [locale] is a language tag; [now] defaults to the current time. With
/// [showOff] false an off backup still reports its last result (the "Back up
/// now" row, which works whether or not it is automatic or paused).
String backupStatusText(
  AppLocalizations l10n,
  BackupState state,
  String locale, {
  DateTime? now,
  bool showOff = true,
}) {
  if (state.running) return l10n.backupRunning;
  if (showOff && state.paused) return l10n.backupPaused;
  switch (state.lastError) {
    case BackupError.unavailable:
      return DriveBackup.owns(state.location)
          ? l10n.backupErrorDriveAccess
          : l10n.backupErrorUnavailable;
    case BackupError.failed:
      return l10n.backupErrorFailed;
    case BackupError.offline:
      return l10n.backupErrorOffline;
    case BackupError.storageFull:
      return l10n.backupErrorStorageFull;
    case null:
      break;
  }
  if (state.location == null || (showOff && !state.auto)) return l10n.backupOff;
  final last = state.lastSuccessAt;
  if (last == null) return l10n.backupNever;
  final day = diaryDayLabel(l10n, locale, last, now: now);
  return l10n.backupLast('$day ${DateFormat.Hm(locale).format(last)}');
}

/// A file size in decimal units (1 KB = 1000 B): whole KB (at least 1) below a
/// megabyte, else MB with one decimal. [locale] is a language tag.
String formatBytes(AppLocalizations l10n, String locale, int bytes) {
  if (bytes < 1000000) {
    return l10n.sizeKb('${(bytes / 1000).round().clamp(1, 999)}');
  }
  return l10n.sizeMb(formatOneDecimal(locale, bytes / 1000000));
}
