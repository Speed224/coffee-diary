import 'package:material_ui/material_ui.dart';

import 'generated/app_localizations.dart';

export 'generated/app_localizations.dart';

/// Localization delegates shared by the app and the test helper.
const appLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];

/// Shortcut to the generated localizations of the nearest [Localizations].
extension L10nContext on BuildContext {
  /// The app's localized strings.
  AppLocalizations get l10n => AppLocalizations.of(this);
}
