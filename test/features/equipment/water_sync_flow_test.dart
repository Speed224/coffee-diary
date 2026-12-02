import 'dart:io';

import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/fake_https_fetcher.dart';
import '../../helpers/pump_app.dart';

// Sync online from the Waters list (ADR-0043): the fake fetcher serves the
// repository's data/ (pump_app), never the network.

Finder _tagOn(String title, String tag) => find.descendant(
  of: find.widgetWithText(ListTile, title),
  matching: find.text(tag),
);

void main() {
  testWidgets('Waters: Sync adds the list, pickers tag it, an edit makes '
      'it "Yours"', (tester) async {
    usePhoneView(tester);
    await pumpCoffeeDiary(tester);
    await goTo(tester, AppRoutes.waters);
    expect(find.textContaining('tap Sync to download a list'), findsOneWidget);

    await tapAndSettle(tester, find.byTooltip('Sync online'));
    expect(find.text('12 added'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10)); // closes the sheet
    await tester.pumpAndSettle();
    expect(_tagOn('Levissima', 'Coffee Diary'), findsOneWidget);

    // Nothing new: a snackbar, no sheet.
    await tapAndSettle(tester, find.byTooltip('Sync online'));
    expect(find.text('Up to date'), findsOneWidget);
    expect(find.text('12 added'), findsNothing);

    // An edit makes it the user's.
    await tapAndSettle(tester, find.text('Levissima'));
    await tester.ensureVisible(fieldOf('Notes'));
    await typeInto(tester, 'Notes', 'My bottle');
    await tapSave(tester);
    expect(_tagOn('Levissima', 'Yours'), findsOneWidget);
    expect(_tagOn('Panna', 'Coffee Diary'), findsOneWidget);

    // The brew form's water picker shows the same tags.
    await goTo(tester, AppRoutes.brewNew);
    final picker = find.widgetWithText(PickerField, 'Brew water');
    await tester.ensureVisible(picker);
    await tapAndSettle(tester, picker);
    expect(_tagOn('Panna', 'Coffee Diary'), findsOneWidget);
    expect(_tagOn('Levissima', 'Yours'), findsOneWidget);
  });

  testWidgets('an unexpected error (TLS) ends in a snackbar, nothing written', (
    tester,
  ) async {
    usePhoneView(tester);
    final db = await pumpCoffeeDiary(
      tester,
      fetcher: () =>
          FakeHttpsFetcher.dataDir()
            ..error = const TlsException('bad certificate'),
    );
    await goTo(tester, AppRoutes.waters);
    await tapAndSettle(tester, find.byTooltip('Sync online'));
    expect(find.text('Sync failed. Nothing changed.'), findsOneWidget);
    expect(await db.select(db.waters).get(), isEmpty);
    // The button works again.
    final button = find.ancestor(
      of: find.byTooltip('Sync online'),
      matching: find.byType(IconButton),
    );
    expect(tester.widget<IconButton>(button).onPressed, isNotNull);
  });
}
