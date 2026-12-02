import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// ADR-0037, ADR-0043: `INTERNET` ships only with the pin that blocks ML Kit
/// telemetry and an HTTPS-only, system-CA base config.
void main() {
  test('the release manifest wires the zero pin on googleapis.com', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(
      manifest,
      contains('android:networkSecurityConfig="@xml/network_security_config"'),
    );
    final nsc = File('android/app/src/main/res/xml/network_security_config.xml')
        .readAsStringSync();
    expect(
      nsc,
      contains('<domain includeSubdomains="true">googleapis.com</domain>'),
    );
    expect(
      nsc,
      contains(
        '<pin digest="SHA-256">AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=</pin>',
      ),
    );
    // An expiration or overridePins would silently lift the block.
    expect(nsc, isNot(contains('expiration')));
    expect(nsc, isNot(contains('overridePins')));
    // ADR-0043: the Java stack never sends cleartext nor trusts user CAs.
    expect(nsc, contains('<base-config cleartextTrafficPermitted="false">'));
    expect(nsc, contains('<certificates src="system" />'));
    expect(nsc, isNot(contains('src="user"')));
  });
}
