import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// R8 (release only) dropped the no-arg constructors of ML Kit's component
// registrars, so OCR failed on every photo in release builds. The keep rule
// and its wiring must stay (verified on a release APK, M7 fix).
void main() {
  test('release build keeps the ML Kit registrars', () {
    final rules = File('android/app/proguard-rules.pro').readAsStringSync();
    expect(
      rules.replaceAll(RegExp(r'\s+'), ' '),
      contains(
        '-keep class * implements '
        'com.google.firebase.components.ComponentRegistrar { <init>(); }',
      ),
    );
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('proguardFiles("proguard-rules.pro")'));
  });
}
