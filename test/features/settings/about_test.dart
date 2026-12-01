import 'package:coffee_diary/app/licenses.dart';
import 'package:coffee_diary/core/export/app_version.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_file_transfer.dart';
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

  testWidgets('website and online privacy links open the browser', (
    tester,
  ) async {
    final files = FakeFileTransfer();
    await pumpCoffeeDiary(
      tester,
      overrides: [fileTransferProvider.overrideWithValue(files)],
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Website'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('speed224.dev/coffee-diary'), findsOneWidget);
    await tester.tap(find.text('Website'));
    await tester.pumpAndSettle();
    expect(files.openedUrls, ['https://speed224.dev/coffee-diary/']);

    files.openUrlResult = false;
    await tester.tap(find.text('Privacy'));
    await tester.pumpAndSettle();
    final online = find.text(
      'Online version: speed224.dev/coffee-diary/privacy',
    );
    await tester.scrollUntilVisible(
      online,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(online);
    await tester.pumpAndSettle();
    expect(files.openedUrls.last, 'https://speed224.dev/coffee-diary/privacy/');
    expect(find.text('No app on this device can open the link.'), findsOne);
  });
}
