import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/features/settings/ui/backup_status.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  const drive = BackupLocation(ref: 'gdrive:a@b.c?folder=f', label: 'D');
  const folder = BackupLocation(ref: 'content://t', label: 'F');

  test('offline is neutral; a lost Drive grant says reconnect', () {
    const offline = BackupState(
      location: drive,
      auto: true,
      lastError: BackupError.offline,
    );
    expect(backupStatusText(l10n, offline, 'en'), l10n.backupErrorOffline);
    expect(offline.failing, isFalse);

    const gone = BackupState(
      location: drive,
      lastError: BackupError.unavailable,
    );
    expect(backupStatusText(l10n, gone, 'en'), l10n.backupErrorDriveAccess);
    expect(gone.failing, isTrue);
    expect(
      backupStatusText(
        l10n,
        const BackupState(location: folder, lastError: BackupError.unavailable),
        'en',
      ),
      l10n.backupErrorUnavailable,
    );
  });

  test('offline turns red once the last backup is over 7 days old', () {
    final now = DateTime.utc(2026, 12, 10);
    BackupState since(int days) => BackupState(
      location: drive,
      lastError: BackupError.offline,
      lastSuccessAt: now.subtract(Duration(days: days)),
    );
    expect(since(6).failingAt(now), isFalse);
    expect(since(8).failingAt(now), isTrue);
  });
}
