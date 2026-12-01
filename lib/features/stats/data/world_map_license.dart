import 'package:flutter/foundation.dart';

/// Registers the Natural Earth credit with `LicenseRegistry` (call from `main`).
void registerMapLicense() {
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['Natural Earth'],
      'Made with Natural Earth. Free vector and raster map data @ '
      'naturalearthdata.com.\n\n'
      'Natural Earth is in the public domain.',
    );
  });
}
