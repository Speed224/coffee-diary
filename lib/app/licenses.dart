import 'package:flutter/foundation.dart';

import '../features/stats/data/world_map_license.dart';

/// Registers the licenses Flutter cannot collect from pubspec (call once from `main`).
void registerExtraLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['Google ML Kit Text Recognition'],
      'Label reading on Android uses Google ML Kit Text Recognition '
      '(bundled model, runs on the device), subject to the ML Kit terms: '
      'https://developers.google.com/ml-kit/terms\n\n'
      'On iOS the system Vision framework is used instead.',
    );
  });
  registerMapLicense();
}
