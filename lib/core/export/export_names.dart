/// `yyyyMMdd-HHmm` of [local] (a local date-time), for file names.
String exportStamp(DateTime local) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year.toString().padLeft(4, '0')}${two(local.month)}'
      '${two(local.day)}-${two(local.hour)}${two(local.minute)}';
}

/// Name of a user backup: `coffee-diary-YYYYMMDD-HHmm.zip` (local time).
String backupFileName(DateTime now) =>
    'coffee-diary-${exportStamp(now.toLocal())}.zip';

/// Name of a raw copy of the diary files: `coffee-diary-copy-…` (local time).
String diaryCopyFileName(DateTime now) =>
    'coffee-diary-copy-${exportStamp(now.toLocal())}.zip';

/// Name of a brews CSV: `coffee-diary-brews-YYYYMMDD-HHmm.csv` (local time).
String brewsCsvFileName(DateTime now) =>
    'coffee-diary-brews-${exportStamp(now.toLocal())}.csv';

/// Name of a QR card image: `coffee-diary-qr-YYYYMMDD-HHmm.png` (local time).
String qrCardFileName(DateTime now) =>
    'coffee-diary-qr-${exportStamp(now.toLocal())}.png';

/// Name of a share card image: `coffee-diary-card-YYYYMMDD-HHmm.png` (local
/// time).
String shareCardFileName(DateTime now) =>
    'coffee-diary-card-${exportStamp(now.toLocal())}.png';

/// Name of a year card image: `coffee-diary-year-<year>.png`.
String yearCardFileName(int year) => 'coffee-diary-year-$year.png';
