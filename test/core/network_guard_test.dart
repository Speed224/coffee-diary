import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// ADR-0037: the Drive client is the only code that opens connections.
void main() {
  test('only drive_backup.dart opens network connections', () {
    final offenders = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            !f.path.endsWith('core/backup/drive_backup.dart') &&
            RegExp(
              r'HttpClient\(|package:http/|Socket\.connect|WebSocket|SecureSocket|'
              r'RawSocket|RawDatagramSocket|NetworkImage|Image\.network',
            ).hasMatch(f.readAsStringSync()))
          f.path,
    ];
    expect(offenders, isEmpty);
  });
}
