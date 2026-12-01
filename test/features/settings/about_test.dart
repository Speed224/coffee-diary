import 'package:coffee_diary/app/licenses.dart';
import 'package:coffee_diary/core/export/app_version.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('About shows the version, the privacy page and the licenses', (
    tester,
  ) async {
    registerExtraLicenses();
    await pumpCoffeeDiary(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(Scaffold).first),
    );

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(l10n.aboutLicenses),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(appVersion), findsOneWidget);

    await tester.tap(find.text(l10n.aboutPrivacy));
    await tester.pumpAndSettle();
    expect(find.textContaining('keeps all your data on this device'), findsOne);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text(l10n.aboutLicenses));
    await tester.pumpAndSettle();
    expect(find.textContaining('ML Kit'), findsWidgets);
    expect(find.textContaining('Natural Earth'), findsWidgets);
  });
}
