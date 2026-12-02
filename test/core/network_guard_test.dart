import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// ADR-0037, ADR-0043: only the Drive client and the sync fetcher open
/// connections, and iOS has no App Transport Security exceptions.
void main() {
  test('only drive_backup.dart and https_fetcher.dart open connections', () {
    const allowed = [
      'core/backup/drive_backup.dart',
      'core/sync/https_fetcher.dart',
    ];
    final offenders = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            !allowed.any(f.path.endsWith) &&
            RegExp(
              r'HttpClient\(|package:http/|Socket\.connect|WebSocket|SecureSocket|'
              r'RawSocket|RawDatagramSocket|NetworkImage|Image\.network',
            ).hasMatch(f.readAsStringSync()))
          f.path,
    ];
    expect(offenders, isEmpty);
    expect(
      File('ios/Runner/Info.plist').readAsStringSync(),
      isNot(contains('NSAppTransportSecurity')),
    );
  });
}
